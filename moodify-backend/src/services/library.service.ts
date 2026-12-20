import { randomUUID } from 'crypto';
import * as fs from 'fs';
import * as net from 'net';
import * as path from 'path';
import { env } from '../config/env';
import { normalizeManualMood } from '../config/moods';
import { query, withTransaction } from '../db/pool';
import { AppError } from '../middleware/error.middleware';
import {
  extractMoodCategory,
  formatSongResponse,
  resolveOrUpsertSong,
  SongMetadataInput,
  upsertListeningHistoryPlay,
  upsertUserLibraryPlay,
} from '../utils/songUpsert';

export interface DownloadLibraryInput {
  audioUrl?: string;
  title?: string;
  artist?: string;
  thumbnailUrl?: string;
  duration?: number;
  moodCategory?: string;
  youtubeVideoId?: string;
  licenseType?: string;
}

const BLOCKED_MEDIA_HOSTS = new Set([
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'youtu.be',
  'music.youtube.com',
]);

const ALLOWED_AUDIO_MIME: Record<string, string> = {
  'audio/mpeg': '.mp3',
  'audio/mp3': '.mp3',
  'audio/wav': '.wav',
  'audio/x-wav': '.wav',
  'audio/ogg': '.ogg',
  'audio/mp4': '.m4a',
  'audio/aac': '.aac',
};

const MAX_AUDIO_BYTES = 25 * 1024 * 1024; // 25 MB

export class LibraryService {
  async getLibrary(userId: string, mood?: string) {
    const cleanMood = mood?.trim();
    const filterByMood =
      cleanMood && cleanMood.toLowerCase() !== 'all' ? cleanMood : null;

    if (filterByMood && !normalizeManualMood(filterByMood)) {
      throw new AppError(
        400,
        'Invalid mood filter. Supported: All, Happy, Sad, Relaxed, Energetic, Romantic, Chill.',
      );
    }

    const params: unknown[] = [userId];
    let sql = `
      SELECT
        ul.library_id,
        ul.mood_category,
        ul.moods,
        ul.audio_path,
        ul.downloaded_at,
        ul.play_count,
        ul.last_played_at,
        s.id AS song_id,
        s.provider,
        s.provider_track_id,
        s.youtube_video_id,
        s.title,
        s.artist,
        s.artwork_url,
        s.duration,
        s.watch_url,
        s.genre,
        COALESCE(s.embeddable, TRUE) AS embeddable,
        s.embed_restriction_reason
      FROM user_library ul
      INNER JOIN songs s ON s.id = ul.song_id
      WHERE ul.user_id = $1
    `;

    if (filterByMood) {
      params.push(filterByMood);
      sql += ` AND (
        LOWER(ul.mood_category) = LOWER($2)
        OR EXISTS (
          SELECT 1 FROM unnest(ul.moods) AS m WHERE LOWER(m) = LOWER($2)
        )
      )`;
    }

    sql += ` ORDER BY COALESCE(ul.last_played_at, ul.downloaded_at) DESC, ul.downloaded_at DESC`;

    const result = await query<{
      library_id: string;
      mood_category: string;
      moods: string[] | null;
      audio_path: string | null;
      downloaded_at: Date;
      play_count: number;
      last_played_at: Date | null;
      song_id: string;
      provider: string;
      provider_track_id: string;
      youtube_video_id: string | null;
      title: string;
      artist: string;
      artwork_url: string | null;
      duration: number;
      watch_url: string | null;
      genre: string | null;
      embeddable: boolean;
      embed_restriction_reason: string | null;
    }>(sql, params);

    return {
      mood: filterByMood ?? 'All',
      items: result.rows.map((r) => ({
        libraryId: r.library_id,
        moodCategory: r.mood_category,
        moods: r.moods ?? [],
        audioPath: r.audio_path,
        streamUrl: r.audio_path ? `/api/library/${r.library_id}/stream` : null,
        downloadedAt: r.downloaded_at,
        lastPlayedAt: r.last_played_at ?? r.downloaded_at,
        playCount: r.play_count ?? 1,
        song: formatSongResponse(r, {
          libraryId: r.library_id,
          audioPath: r.audio_path,
          moodCategory: r.mood_category,
          moods: r.moods,
          playCount: r.play_count,
        }),
      })),
    };
  }

  async savePlayedTrack(
    userId: string,
    input: SongMetadataInput & { durationPlayed?: number; completed?: boolean },
  ) {
    const moodCategory = extractMoodCategory(input);
    const lookupKey = (
      input.id ??
      input.songId ??
      input.youtubeVideoId ??
      input.streamUrl ??
      ''
    ).trim();

    return withTransaction(async (client) => {
      const song = await resolveOrUpsertSong(client, lookupKey, input, {
        requirePlayable: true,
      });
      const libRow = await upsertUserLibraryPlay(
        client,
        userId,
        song.id,
        moodCategory,
      );
      const histRow = await upsertListeningHistoryPlay(
        client,
        userId,
        song.id,
        {
          durationPlayed: input.durationPlayed,
          moodCategory,
          completed: input.completed,
        },
      );

      return {
        libraryId: libRow.library_id,
        moodCategory: libRow.mood_category,
        moods: libRow.moods,
        playCount: libRow.play_count,
        lastPlayedAt: libRow.last_played_at,
        historyId: histRow.id,
        song: formatSongResponse(song, {
          libraryId: libRow.library_id,
          audioPath: libRow.audio_path,
          moodCategory: libRow.mood_category,
          moods: libRow.moods,
          playCount: libRow.play_count,
        }),
      };
    });
  }

  async downloadAuthorizedTrack(userId: string, input: DownloadLibraryInput) {
    const moodCfg = normalizeManualMood(input.moodCategory ?? '');
    if (!moodCfg) {
      throw new AppError(
        400,
        'moodCategory is required (Happy, Sad, Relaxed, Energetic, Romantic, Chill).',
      );
    }

    const title = (input.title ?? '').trim();
    const artist = (input.artist ?? '').trim() || 'Unknown Artist';
    if (!title) {
      throw new AppError(400, 'title is required.');
    }

    const audioUrl = (input.audioUrl ?? '').trim();
    if (!audioUrl) {
      throw new AppError(
        400,
        'An authorized downloadable audioUrl is required.',
      );
    }

    const parsedUrl = this.validateAuthorizedAudioUrl(audioUrl);

    if (
      input.licenseType &&
      !['royalty-free', 'creative-commons', 'licensed'].includes(
        input.licenseType.toLowerCase(),
      )
    ) {
      throw new AppError(
        403,
        'Only royalty-free, Creative Commons, or licensed audio sources may be downloaded.',
      );
    }

    const { buffer, ext } = await this.fetchAndValidateAudio(parsedUrl);

    const safeUserDir = `user_${userId.replace(/[^a-zA-Z0-9_-]/g, '')}`;
    const fileName = `song_${randomUUID()}${ext}`;
    const relativeAudioPath = path.posix.join(safeUserDir, fileName);
    const fullDir = path.join(env.audioStoragePath, safeUserDir);
    const fullFilePath = path.join(fullDir, fileName);

    await fs.promises.mkdir(fullDir, { recursive: true });
    await fs.promises.writeFile(fullFilePath, buffer);

    try {
      return await withTransaction(async (client) => {
        const songId = randomUUID();
        const songRes = await client.query<{
          id: string;
          title: string;
          artist: string;
          artwork_url: string | null;
          duration: number;
        }>(
          `INSERT INTO songs (
             id, provider, provider_track_id, title, artist, artwork_url, duration, genre, created_at, updated_at
           )
           VALUES ($1, 'authorized', $2, $3, $4, $5, $6, $7, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
           ON CONFLICT (provider, provider_track_id)
           DO UPDATE SET
             title = EXCLUDED.title,
             artist = EXCLUDED.artist,
             artwork_url = COALESCE(EXCLUDED.artwork_url, songs.artwork_url),
             updated_at = CURRENT_TIMESTAMP
           RETURNING id, title, artist, artwork_url, duration`,
          [
            songId,
            audioUrl,
            title,
            artist,
            input.thumbnailUrl ?? null,
            Math.max(0, Math.round(input.duration ?? 0)),
            moodCfg.category,
          ],
        );

        const songRow = songRes.rows[0];
        const libRow = await upsertUserLibraryPlay(
          client,
          userId,
          songRow.id,
          moodCfg.category,
          relativeAudioPath,
        );

        return {
          libraryId: libRow.library_id,
          moodCategory: libRow.mood_category,
          moods: libRow.moods,
          audioPath: libRow.audio_path,
          streamUrl: `/api/library/${libRow.library_id}/stream`,
          downloadedAt: libRow.downloaded_at,
          song: {
            id: songRow.id,
            title: songRow.title,
            artist: songRow.artist,
            thumbnailUrl: songRow.artwork_url,
            duration: songRow.duration,
          },
        };
      });
    } catch (err) {
      await fs.promises.unlink(fullFilePath).catch(() => undefined);
      throw err;
    }
  }

  async getStreamableAudio(userId: string, libraryId: string) {
    const res = await query<{
      library_id: string;
      user_id: string;
      audio_path: string | null;
    }>(
      `SELECT library_id, user_id, audio_path
       FROM user_library
       WHERE library_id = $1
       LIMIT 1`,
      [libraryId],
    );

    if (res.rows.length === 0) {
      throw new AppError(404, 'Library item not found.');
    }

    const row = res.rows[0];
    if (row.user_id !== userId) {
      throw new AppError(
        403,
        'You do not have permission to stream this library item.',
      );
    }

    if (!row.audio_path) {
      throw new AppError(404, 'No local audio file exists for this entry.');
    }

    const storageRoot = path.resolve(env.audioStoragePath);
    const resolvedPath = path.resolve(storageRoot, row.audio_path);
    if (!resolvedPath.startsWith(storageRoot + path.sep)) {
      throw new AppError(403, 'Invalid audio file path.');
    }

    if (!fs.existsSync(resolvedPath)) {
      throw new AppError(404, 'Audio file not found on storage.');
    }

    const stat = await fs.promises.stat(resolvedPath);
    const ext = path.extname(resolvedPath).toLowerCase();
    const mimeType =
      ext === '.wav'
        ? 'audio/wav'
        : ext === '.ogg'
          ? 'audio/ogg'
          : ext === '.m4a'
            ? 'audio/mp4'
            : 'audio/mpeg';

    return {
      filePath: resolvedPath,
      fileSize: stat.size,
      mimeType,
    };
  }

  async removeLibraryItem(userId: string, libraryIdOrSongId: string) {
    const owned = await query<{
      library_id: string;
      audio_path: string | null;
    }>(
      `SELECT library_id, audio_path
       FROM user_library
       WHERE (library_id = $1 OR song_id = $1) AND user_id = $2
       LIMIT 1`,
      [libraryIdOrSongId, userId],
    );

    if (owned.rows.length === 0) {
      const other = await query<{ user_id: string }>(
        'SELECT user_id FROM user_library WHERE library_id = $1 LIMIT 1',
        [libraryIdOrSongId],
      );
      if (other.rows.length > 0 && other.rows[0].user_id !== userId) {
        throw new AppError(
          403,
          'You do not have permission to remove this library item.',
        );
      }
      return { success: true, removed: false };
    }
    const row = owned.rows[0];

    await query('DELETE FROM user_library WHERE library_id = $1', [
      row.library_id,
    ]);

    if (row.audio_path) {
      const storageRoot = path.resolve(env.audioStoragePath);
      const resolvedPath = path.resolve(storageRoot, row.audio_path);
      if (resolvedPath.startsWith(storageRoot + path.sep)) {
        await fs.promises.unlink(resolvedPath).catch(() => undefined);
      }
    }

    return { success: true, removed: true };
  }

  private validateAuthorizedAudioUrl(rawUrl: string): URL {
    let parsed: URL;
    try {
      parsed = new URL(rawUrl);
    } catch {
      throw new AppError(400, 'Invalid audioUrl format.');
    }

    const host = parsed.hostname.toLowerCase();
    if (
      BLOCKED_MEDIA_HOSTS.has(host) ||
      host.endsWith('.youtube.com') ||
      host.endsWith('.googlevideo.com')
    ) {
      throw new AppError(
        403,
        'YouTube URLs cannot be downloaded. Only explicitly authorized royalty-free or licensed audio sources are allowed.',
      );
    }

    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
      throw new AppError(400, 'Only HTTP/HTTPS audio URLs are supported.');
    }

    if (this.isPrivateHost(host)) {
      throw new AppError(403, 'Private or internal network URLs are blocked.');
    }

    if (
      env.allowedAudioHosts.length > 0 &&
      !env.allowedAudioHosts.includes(host)
    ) {
      throw new AppError(
        403,
        `Host "${host}" is not in ALLOWED_AUDIO_HOSTS.`,
      );
    }

    return parsed;
  }

  private isPrivateHost(host: string): boolean {
    if (host === 'localhost' || host === '::1') return true;
    const ipType = net.isIP(host);
    if (ipType === 4) {
      const parts = host.split('.').map(Number);
      if (parts[0] === 10 || parts[0] === 127 || parts[0] === 0) return true;
      if (parts[0] === 169 && parts[1] === 254) return true;
      if (parts[0] === 192 && parts[1] === 168) return true;
      if (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) return true;
    }
    return false;
  }

  private async fetchAndValidateAudio(
    url: URL,
  ): Promise<{ buffer: Buffer; ext: string }> {
    let response: Response;
    try {
      response = await fetch(url.toString(), {
        signal: AbortSignal.timeout(15000),
      });
    } catch {
      throw new AppError(502, 'Failed to download audio from authorized source.');
    }

    if (!response.ok) {
      throw new AppError(
        502,
        `Authorized audio host returned status ${response.status}.`,
      );
    }

    if (response.url) {
      this.validateAuthorizedAudioUrl(response.url);
    }

    const contentType = (response.headers.get('content-type') ?? '')
      .split(';')[0]
      .trim()
      .toLowerCase();
    const ext = ALLOWED_AUDIO_MIME[contentType];
    if (!ext) {
      throw new AppError(
        400,
        `Unsupported audio MIME type "${contentType || 'unknown'}".`,
      );
    }

    const contentLength = parseInt(
      response.headers.get('content-length') ?? '0',
      10,
    );
    if (contentLength > MAX_AUDIO_BYTES) {
      throw new AppError(400, 'Audio file exceeds 25 MB maximum size.');
    }

    const buffer = Buffer.from(await response.arrayBuffer());
    if (buffer.length === 0 || buffer.length > MAX_AUDIO_BYTES) {
      throw new AppError(400, 'Invalid or oversized audio payload.');
    }

    return { buffer, ext };
  }
}

export const libraryService = new LibraryService();

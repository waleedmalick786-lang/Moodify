import { randomUUID } from 'crypto';
import * as net from 'net';
import { PoolClient } from 'pg';
import { normalizeManualMood } from '../config/moods';
import { AppError } from '../middleware/error.middleware';

export interface SongMetadataInput {
  id?: string;
  songId?: string;
  youtubeVideoId?: string | null;
  title?: string;
  artist?: string;
  thumbnailUrl?: string | null;
  artworkUrl?: string | null;
  duration?: number;
  videoUrl?: string | null;
  streamUrl?: string | null;
  publicUrl?: string | null;
  source?: string;
  downloadAllowed?: boolean;
  embeddable?: boolean;
  embedRestrictionReason?: string | null;
  genre?: string | null;
  licenseType?: string | null;
  mood?: string | null;
  moodCategory?: string | null;
}

export interface UpsertedSongRow {
  id: string;
  provider: string;
  provider_track_id: string;
  youtube_video_id: string | null;
  title: string;
  artist: string;
  artwork_url: string | null;
  duration: number;
  watch_url: string | null;
  genre: string | null;
  embeddable?: boolean;
  embed_restriction_reason?: string | null;
}

const BLOCKED_YT_HOSTS = new Set([
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'youtu.be',
  'music.youtube.com',
]);

function isDisallowedStreamUrl(rawUrl: string): boolean {
  if (rawUrl.startsWith('/api/library/')) return false;
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    return true;
  }
  const host = parsed.hostname.toLowerCase();
  if (
    BLOCKED_YT_HOSTS.has(host) ||
    host.endsWith('.youtube.com') ||
    host.endsWith('.googlevideo.com')
  ) {
    return true;
  }
  if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return true;
  if (host === 'localhost' || host === '::1') return true;
  if (net.isIP(host) === 4) {
    const parts = host.split('.').map(Number);
    if (parts[0] === 10 || parts[0] === 127 || parts[0] === 0) return true;
    if (parts[0] === 169 && parts[1] === 254) return true;
    if (parts[0] === 192 && parts[1] === 168) return true;
    if (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) return true;
  }
  return false;
}

export function extractMoodCategory(
  meta: Pick<SongMetadataInput, 'mood' | 'moodCategory' | 'genre'>,
): string | null {
  for (const candidate of [meta.moodCategory, meta.mood]) {
    if (candidate && candidate.trim()) {
      const normalized = normalizeManualMood(candidate);
      if (normalized) return normalized.category;
    }
  }
  return null;
}

export async function resolveOrUpsertSong(
  client: PoolClient,
  songIdOrVideoId: string,
  meta: SongMetadataInput = {},
  options: { requirePlayable?: boolean } = {},
): Promise<UpsertedSongRow> {
  const primaryKey = (songIdOrVideoId || meta.id || meta.songId || '').trim();
  const secondaryKey = (
    meta.streamUrl?.trim() ||
    meta.youtubeVideoId?.trim() ||
    ''
  );

  if (primaryKey) {
    const existing = await client.query<UpsertedSongRow>(
      `SELECT id, provider, provider_track_id, youtube_video_id, title, artist,
              artwork_url, duration, watch_url, genre,
              COALESCE(embeddable, TRUE) AS embeddable, embed_restriction_reason
       FROM songs
       WHERE id = $1 OR provider_track_id = $1 OR youtube_video_id = $1
          OR ($2 <> '' AND (provider_track_id = $2 OR youtube_video_id = $2))
       LIMIT 1`,
      [primaryKey, secondaryKey],
    );

    if (existing.rows.length > 0) {
      return existing.rows[0];
    }
  }

  const title = (meta.title ?? '').trim();
  if (!title) {
    throw new AppError(
      404,
      'Song not found. Provide valid track metadata when referencing a new song.',
    );
  }

  const streamUrl = meta.streamUrl?.trim() || null;
  const ytCandidate = meta.youtubeVideoId?.trim() || null;
  const isAuthorized =
    meta.source === 'authorized' || (Boolean(streamUrl) && !ytCandidate);

  let provider: 'youtube' | 'authorized';
  let providerTrackId: string;
  let youtubeVideoId: string | null = null;
  let watchUrl: string | null = null;

  if (isAuthorized) {
    const authUrl = streamUrl || primaryKey;
    if (!authUrl || isDisallowedStreamUrl(authUrl)) {
      throw new AppError(
        403,
        'Only valid authorized audio URLs or library streams can be saved as native audio.',
      );
    }
    provider = 'authorized';
    providerTrackId = authUrl;
    watchUrl = meta.publicUrl?.trim() || meta.videoUrl?.trim() || authUrl;
  } else {
    if (options.requirePlayable && meta.embeddable === false) {
      throw new AppError(
        400,
        'This YouTube track does not allow embedded playback.',
      );
    }
    const ytId =
      ytCandidate ||
      (/^[a-zA-Z0-9_-]{6,20}$/.test(primaryKey) ? primaryKey : '');
    if (!ytId) {
      throw new AppError(
        400,
        'A valid YouTube video ID or authorized streamUrl is required.',
      );
    }
    provider = 'youtube';
    providerTrackId = ytId;
    youtubeVideoId = ytId;
    watchUrl =
      meta.videoUrl?.trim() || `https://www.youtube.com/watch?v=${ytId}`;
  }

  const isEmbeddable = isAuthorized ? false : meta.embeddable !== false;
  const embedReason = meta.embedRestrictionReason?.trim() || null;

  const upserted = await client.query<UpsertedSongRow>(
    `INSERT INTO songs (
       id, provider, provider_track_id, youtube_video_id, watch_url,
       title, artist, artwork_url, duration, genre, embeddable, embed_restriction_reason,
       created_at, updated_at
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
     ON CONFLICT (provider, provider_track_id)
     DO UPDATE SET
       title = EXCLUDED.title,
       artwork_url = COALESCE(EXCLUDED.artwork_url, songs.artwork_url),
       duration = CASE WHEN EXCLUDED.duration > 0 THEN EXCLUDED.duration ELSE songs.duration END,
       watch_url = COALESCE(EXCLUDED.watch_url, songs.watch_url),
       embeddable = CASE WHEN songs.provider = 'youtube' THEN EXCLUDED.embeddable ELSE songs.embeddable END,
       embed_restriction_reason = COALESCE(EXCLUDED.embed_restriction_reason, songs.embed_restriction_reason),
       updated_at = CURRENT_TIMESTAMP
     RETURNING id, provider, provider_track_id, youtube_video_id, title, artist, artwork_url, duration, watch_url, genre, COALESCE(embeddable, TRUE) AS embeddable, embed_restriction_reason`,
    [
      randomUUID(),
      provider,
      providerTrackId,
      youtubeVideoId,
      watchUrl,
      title,
      meta.artist?.trim() || 'Unknown Artist',
      meta.thumbnailUrl ?? meta.artworkUrl ?? null,
      Math.max(0, Math.round(meta.duration ?? 0)),
      meta.genre ?? extractMoodCategory(meta) ?? null,
      isEmbeddable,
      embedReason,
    ],
  );

  return upserted.rows[0];
}

export async function upsertUserLibraryPlay(
  client: PoolClient,
  userId: string,
  songId: string,
  moodCategory: string | null,
  audioPath: string | null = null,
) {
  const initialMood = moodCategory ?? 'General';
  const initialMoods = moodCategory ? [moodCategory] : [];

  const libRes = await client.query<{
    library_id: string;
    mood_category: string;
    moods: string[];
    audio_path: string | null;
    downloaded_at: Date;
    play_count: number;
    last_played_at: Date;
  }>(
    `INSERT INTO user_library (
       library_id, user_id, song_id, mood_category, moods, audio_path,
       downloaded_at, play_count, last_played_at
     )
     VALUES ($1, $2, $3, $4, $5::text[], $6, CURRENT_TIMESTAMP, 1, CURRENT_TIMESTAMP)
     ON CONFLICT (user_id, song_id)
     DO UPDATE SET
       mood_category = CASE
         WHEN $7::text IS NOT NULL THEN $7::text
         ELSE user_library.mood_category
       END,
       moods = CASE
         WHEN $7::text IS NOT NULL AND NOT ($7::text = ANY(user_library.moods))
           THEN array_append(user_library.moods, $7::text)
         ELSE user_library.moods
       END,
       audio_path = COALESCE(EXCLUDED.audio_path, user_library.audio_path),
       play_count = user_library.play_count + 1,
       last_played_at = CURRENT_TIMESTAMP
     RETURNING library_id, mood_category, moods, audio_path, downloaded_at, play_count, last_played_at`,
    [
      randomUUID(),
      userId,
      songId,
      initialMood,
      initialMoods,
      audioPath,
      moodCategory,
    ],
  );

  return libRes.rows[0];
}

export async function upsertListeningHistoryPlay(
  client: PoolClient,
  userId: string,
  songId: string,
  options: {
    durationPlayed?: number;
    moodCategory?: string | null;
    completed?: boolean;
    incrementPlay?: boolean;
  } = {},
) {
  const durationPlayed = Math.max(0, Math.round(options.durationPlayed ?? 0));
  const moodCategory = options.moodCategory ?? null;
  const completed = options.completed === true;
  const incrementStep = options.incrementPlay === false ? 0 : 1;

  const res = await client.query<{
    id: string;
    played_at: Date;
    duration_played: number;
    mood_category: string | null;
    play_count: number;
    completed: boolean;
  }>(
    `INSERT INTO listening_history (
       id, user_id, song_id, played_at, duration_played, mood_category, play_count, completed
     )
     VALUES ($1, $2, $3, CURRENT_TIMESTAMP, $4, $5, 1, $6)
     ON CONFLICT (user_id, song_id)
     DO UPDATE SET
       played_at = CASE WHEN $7 > 0 THEN CURRENT_TIMESTAMP ELSE listening_history.played_at END,
       duration_played = GREATEST(listening_history.duration_played, EXCLUDED.duration_played),
       mood_category = COALESCE(EXCLUDED.mood_category, listening_history.mood_category),
       play_count = listening_history.play_count + $7,
       completed = listening_history.completed OR EXCLUDED.completed
     RETURNING id, played_at, duration_played, mood_category, play_count, completed`,
    [
      randomUUID(),
      userId,
      songId,
      durationPlayed,
      moodCategory,
      completed,
      incrementStep,
    ],
  );

  return res.rows[0];
}

export interface SongRowForFormat {
  song_id?: string;
  id?: string;
  provider?: string | null;
  provider_track_id?: string | null;
  youtube_video_id?: string | null;
  title: string;
  artist: string;
  artwork_url: string | null;
  duration: number;
  watch_url: string | null;
  genre?: string | null;
  embeddable?: boolean;
  embed_restriction_reason?: string | null;
}

export function formatSongResponse(
  r: SongRowForFormat,
  extra?: {
    libraryId?: string | null;
    audioPath?: string | null;
    moodCategory?: string | null;
    moods?: string[] | null;
    playCount?: number | null;
    isFavorite?: boolean;
  },
) {
  const songId = r.song_id ?? r.id ?? '';
  const isYt = r.provider === 'youtube' || Boolean(r.youtube_video_id);
  const trackId = r.provider_track_id ?? '';
  const resolvedStreamUrl = isYt
    ? null
    : extra?.audioPath && extra?.libraryId
      ? `/api/library/${extra.libraryId}/stream`
      : trackId.startsWith('http')
        ? trackId
        : null;

  return {
    id: songId,
    songId,
    youtubeVideoId: r.youtube_video_id ?? null,
    title: r.title,
    artist: r.artist,
    artworkUrl: r.artwork_url,
    thumbnailUrl: r.artwork_url,
    duration: r.duration,
    videoUrl: isYt ? r.watch_url : null,
    streamUrl: resolvedStreamUrl,
    publicUrl: !isYt ? r.watch_url : null,
    genre: r.genre ?? null,
    mood: extra?.moodCategory ?? null,
    moodCategory: extra?.moodCategory ?? null,
    moods: extra?.moods ?? (extra?.moodCategory ? [extra.moodCategory] : []),
    libraryId: extra?.libraryId ?? null,
    source: isYt ? 'youtube' : 'authorized',
    downloadAllowed: !isYt && trackId.startsWith('http'),
    embeddable: isYt ? r.embeddable !== false : false,
    ...(r.embed_restriction_reason
      ? { embedRestrictionReason: r.embed_restriction_reason }
      : {}),
    playCount: extra?.playCount ?? 0,
    ...(extra?.isFavorite !== undefined ? { isFavorite: extra.isFavorite } : {}),
  };
}


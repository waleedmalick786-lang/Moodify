import { randomUUID } from 'crypto';
import { query, withTransaction } from '../db/pool';
import { AppError } from '../middleware/error.middleware';
import {
  formatSongResponse,
  resolveOrUpsertSong,
  SongMetadataInput,
} from '../utils/songUpsert';

function validateOptionalHttpUrl(raw?: string | null): string | null {
  const trimmed = raw?.trim() ?? '';
  if (!trimmed) return null;
  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    throw new AppError(400, 'coverUrl must be a valid HTTP or HTTPS URL.');
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new AppError(400, 'coverUrl must use http:// or https://.');
  }
  return trimmed;
}

export class PlaylistService {
  /**
   * Fetches all playlists + their ordered songs in a SINGLE SQL LEFT JOIN
   * query (eliminating N+1 per-playlist round trips).
   */
  async getUserPlaylists(userId: string) {
    const res = await query<{
      playlist_id: string;
      name: string;
      description: string | null;
      cover_url: string | null;
      created_at: Date;
      updated_at: Date;
      song_id: string | null;
      provider: string | null;
      provider_track_id: string | null;
      youtube_video_id: string | null;
      title: string | null;
      artist: string | null;
      artwork_url: string | null;
      duration: number | null;
      watch_url: string | null;
      genre: string | null;
      embeddable: boolean | null;
      embed_restriction_reason: string | null;
    }>(
      `SELECT
         p.id AS playlist_id, p.name, p.description, p.cover_url,
         p.created_at, p.updated_at,
         s.id AS song_id, s.provider, s.provider_track_id, s.youtube_video_id,
         s.title, s.artist, s.artwork_url, s.duration, s.watch_url, s.genre,
         COALESCE(s.embeddable, TRUE) AS embeddable, s.embed_restriction_reason
       FROM playlists p
       LEFT JOIN playlist_songs ps ON ps.playlist_id = p.id
       LEFT JOIN songs s ON s.id = ps.song_id
       WHERE p.user_id = $1
       ORDER BY p.updated_at DESC, ps.position ASC NULLS LAST`,
      [userId],
    );

    const grouped = new Map<
      string,
      {
        id: string;
        name: string;
        description: string | null;
        coverUrl: string | null;
        createdAt: Date;
        updatedAt: Date;
        songs: ReturnType<typeof formatSongResponse>[];
      }
    >();

    for (const r of res.rows) {
      let entry = grouped.get(r.playlist_id);
      if (!entry) {
        entry = {
          id: r.playlist_id,
          name: r.name,
          description: r.description,
          coverUrl: r.cover_url,
          createdAt: r.created_at,
          updatedAt: r.updated_at,
          songs: [],
        };
        grouped.set(r.playlist_id, entry);
      }
      if (r.song_id && r.title) {
        entry.songs.push(
          formatSongResponse({
            song_id: r.song_id,
            provider: r.provider,
            provider_track_id: r.provider_track_id,
            youtube_video_id: r.youtube_video_id,
            title: r.title,
            artist: r.artist ?? 'Unknown Artist',
            artwork_url: r.artwork_url,
            duration: r.duration ?? 0,
            watch_url: r.watch_url,
            genre: r.genre,
            embeddable: r.embeddable ?? true,
            embed_restriction_reason: r.embed_restriction_reason,
          }),
        );
      }
    }

    const items = Array.from(grouped.values()).map((pl) => ({
      ...pl,
      songCount: pl.songs.length,
    }));

    return { playlists: items };
  }

  async createPlaylist(
    userId: string,
    input: { name?: string; description?: string; coverUrl?: string },
  ) {
    const name = (input.name ?? '').trim();
    if (!name || name.length > 100) {
      throw new AppError(
        400,
        'Playlist name must be between 1 and 100 characters.',
      );
    }

    const description = input.description?.trim() || null;
    const coverUrl = validateOptionalHttpUrl(input.coverUrl);
    const id = randomUUID();
    const res = await query<{
      id: string;
      name: string;
      description: string | null;
      cover_url: string | null;
      created_at: Date;
      updated_at: Date;
    }>(
      `INSERT INTO playlists (id, user_id, name, description, cover_url, created_at, updated_at)
       VALUES ($1, $2, $3, $4, $5, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
       RETURNING id, name, description, cover_url, created_at, updated_at`,
      [id, userId, name, description, coverUrl],
    );

    const pl = res.rows[0];
    return {
      playlist: {
        id: pl.id,
        name: pl.name,
        description: pl.description,
        coverUrl: pl.cover_url,
        createdAt: pl.created_at,
        updatedAt: pl.updated_at,
        songCount: 0,
        songs: [],
      },
    };
  }

  async getPlaylistById(userId: string, playlistId: string) {
    const pl = await this.assertOwned(userId, playlistId);
    const songs = await this.getPlaylistSongs(pl.id);
    return {
      playlist: {
        id: pl.id,
        name: pl.name,
        description: pl.description,
        coverUrl: pl.cover_url,
        createdAt: pl.created_at,
        updatedAt: pl.updated_at,
        songCount: songs.length,
        songs,
      },
    };
  }

  async updatePlaylist(
    userId: string,
    playlistId: string,
    input: { name?: string; description?: string; coverUrl?: string },
  ) {
    const pl = await this.assertOwned(userId, playlistId);
    const nextName =
      input.name !== undefined ? input.name.trim() : pl.name;
    if (!nextName || nextName.length > 100) {
      throw new AppError(
        400,
        'Playlist name must be between 1 and 100 characters.',
      );
    }

    const nextDesc =
      input.description !== undefined
        ? input.description.trim() || null
        : pl.description;
    const nextCover =
      input.coverUrl !== undefined
        ? validateOptionalHttpUrl(input.coverUrl)
        : pl.cover_url;

    await query(
      `UPDATE playlists
       SET name = $1, description = $2, cover_url = $3, updated_at = CURRENT_TIMESTAMP
       WHERE id = $4`,
      [nextName, nextDesc, nextCover, playlistId],
    );

    return this.getPlaylistById(userId, playlistId);
  }

  async reorderSongs(
    userId: string,
    playlistId: string,
    songIds: string[],
  ) {
    await this.assertOwned(userId, playlistId);
    if (!Array.isArray(songIds) || songIds.length === 0) {
      throw new AppError(400, 'songIds array is required.');
    }

    await withTransaction(async (client) => {
      for (let i = 0; i < songIds.length; i += 1) {
        await client.query(
          `UPDATE playlist_songs
           SET position = $1
           WHERE playlist_id = $2 AND song_id = $3`,
          [i, playlistId, songIds[i]],
        );
      }
      await client.query(
        'UPDATE playlists SET updated_at = CURRENT_TIMESTAMP WHERE id = $1',
        [playlistId],
      );
    });

    return this.getPlaylistById(userId, playlistId);
  }

  async addSong(
    userId: string,
    playlistId: string,
    songIdOrVideoId: string,
    meta: SongMetadataInput = {},
  ) {
    await this.assertOwned(userId, playlistId);
    const key = (songIdOrVideoId || meta.streamUrl || meta.youtubeVideoId || '').trim();
    if (!key) {
      throw new AppError(400, 'songId is required.');
    }

    await withTransaction(async (client) => {
      const song = await resolveOrUpsertSong(client, key, meta);
      const songId = song.id;
      const dup = await client.query<{ id: string }>(
        'SELECT id FROM playlist_songs WHERE playlist_id = $1 AND song_id = $2 LIMIT 1',
        [playlistId, songId],
      );
      if (dup.rows.length > 0) {
        throw new AppError(409, 'Song is already in this playlist.');
      }

      const maxRes = await client.query<{ max_pos: number | null }>(
        'SELECT MAX(position) AS max_pos FROM playlist_songs WHERE playlist_id = $1',
        [playlistId],
      );
      const nextPos = (maxRes.rows[0]?.max_pos ?? -1) + 1;

      await client.query(
        `INSERT INTO playlist_songs (id, playlist_id, song_id, position, added_at)
         VALUES ($1, $2, $3, $4, CURRENT_TIMESTAMP)`,
        [randomUUID(), playlistId, songId, nextPos],
      );
      await client.query(
        'UPDATE playlists SET updated_at = CURRENT_TIMESTAMP WHERE id = $1',
        [playlistId],
      );
    });

    return this.getPlaylistById(userId, playlistId);
  }

  async removeSong(
    userId: string,
    playlistId: string,
    songIdOrVideoId: string,
  ) {
    await this.assertOwned(userId, playlistId);
    const songRes = await query<{ id: string }>(
      `SELECT id FROM songs
       WHERE id = $1 OR provider_track_id = $1 OR youtube_video_id = $1
       LIMIT 1`,
      [songIdOrVideoId],
    );
    if (songRes.rows.length > 0) {
      await withTransaction(async (client) => {
        await client.query(
          'DELETE FROM playlist_songs WHERE playlist_id = $1 AND song_id = $2',
          [playlistId, songRes.rows[0].id],
        );
        await client.query(
          'UPDATE playlists SET updated_at = CURRENT_TIMESTAMP WHERE id = $1',
          [playlistId],
        );
      });
    }
    return { success: true };
  }

  async deletePlaylist(userId: string, playlistId: string) {
    await this.assertOwned(userId, playlistId);
    await query('DELETE FROM playlists WHERE id = $1', [playlistId]);
    return { success: true };
  }

  private async assertOwned(userId: string, playlistId: string) {
    const res = await query<{
      id: string;
      user_id: string;
      name: string;
      description: string | null;
      cover_url: string | null;
      created_at: Date;
      updated_at: Date;
    }>(
      'SELECT id, user_id, name, description, cover_url, created_at, updated_at FROM playlists WHERE id = $1 LIMIT 1',
      [playlistId],
    );
    if (res.rows.length === 0) {
      throw new AppError(404, 'Playlist not found.');
    }
    if (res.rows[0].user_id !== userId) {
      throw new AppError(
        403,
        'You do not have permission to access this playlist.',
      );
    }
    return res.rows[0];
  }

  private async getPlaylistSongs(playlistId: string) {
    const res = await query<{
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
    }>(
      `SELECT
         s.id AS song_id, s.provider, s.provider_track_id,
         s.youtube_video_id, s.title, s.artist,
         s.artwork_url, s.duration, s.watch_url, s.genre,
         COALESCE(s.embeddable, TRUE) AS embeddable, s.embed_restriction_reason
       FROM playlist_songs ps
       INNER JOIN songs s ON s.id = ps.song_id
       WHERE ps.playlist_id = $1
       ORDER BY ps.position ASC`,
      [playlistId],
    );
    return res.rows.map((s) => formatSongResponse(s));
  }
}

export const playlistService = new PlaylistService();

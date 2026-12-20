import { randomUUID } from 'crypto';
import { query, withTransaction } from '../db/pool';
import { AppError } from '../middleware/error.middleware';
import {
  formatSongResponse,
  resolveOrUpsertSong,
  SongMetadataInput,
} from '../utils/songUpsert';

export type { SongMetadataInput };

export class FavoriteService {
  async getFavorites(userId: string) {
    const res = await query<{
      fav_id: string;
      created_at: Date;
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
         f.id AS fav_id, f.created_at,
         s.id AS song_id, s.provider, s.provider_track_id,
         s.youtube_video_id, s.title, s.artist,
         s.artwork_url, s.duration, s.watch_url, s.genre,
         COALESCE(s.embeddable, TRUE) AS embeddable, s.embed_restriction_reason
       FROM favorites f
       INNER JOIN songs s ON s.id = f.song_id
       WHERE f.user_id = $1
       ORDER BY f.created_at DESC`,
      [userId],
    );

    return {
      favorites: res.rows.map((r) => ({
        id: r.fav_id,
        createdAt: r.created_at,
        song: formatSongResponse(r, { isFavorite: true }),
      })),
    };
  }

  async addFavorite(
    userId: string,
    songIdOrVideoId: string,
    meta: SongMetadataInput = {},
  ) {
    return withTransaction(async (client) => {
      const song = await resolveOrUpsertSong(client, songIdOrVideoId, meta);
      const existing = await client.query<{ id: string }>(
        'SELECT id FROM favorites WHERE user_id = $1 AND song_id = $2 LIMIT 1',
        [userId, song.id],
      );
      if (existing.rows.length > 0) {
        throw new AppError(409, 'Song is already in your favourites.');
      }

      const favId = randomUUID();
      const inserted = await client.query<{ id: string; created_at: Date }>(
        `INSERT INTO favorites (id, user_id, song_id, created_at)
         VALUES ($1, $2, $3, CURRENT_TIMESTAMP)
         RETURNING id, created_at`,
        [favId, userId, song.id],
      );

      return {
        favorite: {
          id: inserted.rows[0].id,
          createdAt: inserted.rows[0].created_at,
          song: formatSongResponse(song, { isFavorite: true }),
        },
      };
    });
  }

  async removeFavorite(userId: string, songIdOrVideoId: string) {
    const songRes = await query<{ id: string }>(
      `SELECT id FROM songs
       WHERE id = $1 OR provider_track_id = $1 OR youtube_video_id = $1
       LIMIT 1`,
      [songIdOrVideoId],
    );
    if (songRes.rows.length === 0) {
      return { success: true, removed: false };
    }

    const del = await query(
      'DELETE FROM favorites WHERE user_id = $1 AND song_id = $2',
      [userId, songRes.rows[0].id],
    );
    return { success: true, removed: (del.rowCount ?? 0) > 0 };
  }
}

export const favoriteService = new FavoriteService();

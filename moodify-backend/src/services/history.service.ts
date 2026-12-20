import { query, withTransaction } from '../db/pool';
import { AppError } from '../middleware/error.middleware';
import {
  extractMoodCategory,
  formatSongResponse,
  resolveOrUpsertSong,
  SongMetadataInput,
  upsertListeningHistoryPlay,
} from '../utils/songUpsert';

export class HistoryService {
  async recordPlay(
    userId: string,
    input: SongMetadataInput & {
      durationPlayed?: number;
      completed?: boolean;
      isProgressUpdate?: boolean;
    },
  ) {
    const songKey = (
      input.songId ??
      input.id ??
      input.youtubeVideoId ??
      input.streamUrl ??
      ''
    ).trim();
    if (!songKey) {
      throw new AppError(400, 'songId is required.');
    }

    const moodCategory = extractMoodCategory(input);

    return withTransaction(async (client) => {
      const song = await resolveOrUpsertSong(client, songKey, input);
      const inserted = await upsertListeningHistoryPlay(
        client,
        userId,
        song.id,
        {
          durationPlayed: input.durationPlayed,
          moodCategory,
          completed: input.completed,
          incrementPlay: input.isProgressUpdate !== true,
        },
      );

      return {
        id: inserted.id,
        songId: song.id,
        playedAt: inserted.played_at,
        durationPlayed: inserted.duration_played,
        moodCategory: inserted.mood_category,
        playCount: inserted.play_count,
        completed: inserted.completed,
      };
    });
  }

  async getHistory(userId: string, page = 1, limit = 20) {
    const safePage = Math.max(1, page);
    const safeLimit = Math.min(100, Math.max(1, limit));
    const offset = (safePage - 1) * safeLimit;

    const [rowsRes, countRes] = await Promise.all([
      query<{
        id: string;
        played_at: Date;
        duration_played: number;
        mood_category: string | null;
        play_count: number;
        completed: boolean;
        song_id: string;
        provider: string;
        provider_track_id: string;
        title: string;
        artist: string;
        artwork_url: string | null;
        duration: number;
        youtube_video_id: string | null;
        watch_url: string | null;
        genre: string | null;
        embeddable: boolean;
        embed_restriction_reason: string | null;
      }>(
        `SELECT
           lh.id, lh.played_at, lh.duration_played,
           lh.mood_category, lh.play_count, lh.completed,
           s.id AS song_id, s.provider, s.provider_track_id,
           s.title, s.artist, s.artwork_url, s.duration,
           s.youtube_video_id, s.watch_url, s.genre,
           COALESCE(s.embeddable, TRUE) AS embeddable, s.embed_restriction_reason
         FROM listening_history lh
         INNER JOIN songs s ON s.id = lh.song_id
         WHERE lh.user_id = $1
         ORDER BY lh.played_at DESC
         LIMIT $2 OFFSET $3`,
        [userId, safeLimit, offset],
      ),
      query<{ count: string }>(
        'SELECT COUNT(*)::text AS count FROM listening_history WHERE user_id = $1',
        [userId],
      ),
    ]);

    return {
      history: rowsRes.rows.map((r) => ({
        id: r.id,
        playedAt: r.played_at,
        durationPlayed: r.duration_played,
        moodCategory: r.mood_category,
        playCount: r.play_count ?? 1,
        completed: r.completed ?? false,
        song: formatSongResponse(r, {
          moodCategory: r.mood_category,
          playCount: r.play_count,
        }),
      })),
      page: safePage,
      limit: safeLimit,
      total: parseInt(countRes.rows[0]?.count ?? '0', 10),
    };
  }
}

export const historyService = new HistoryService();

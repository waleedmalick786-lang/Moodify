import { Router } from 'express';
import { query } from '../db/pool';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { AppError } from '../middleware/error.middleware';
import { sendSuccess } from '../utils/response';

const router = Router();

router.patch(
  '/profile',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = (req.body ?? {}) as { name?: string; fullName?: string };
      const name = (body.fullName ?? body.name ?? '').trim();
      if (name.length < 2 || name.length > 80) {
        throw new AppError(400, 'Name must be between 2 and 80 characters.');
      }
      const updated = await query<{
        id: string;
        name: string;
        email: string;
        created_at: Date;
      }>(
        `UPDATE users
         SET name = $1, updated_at = CURRENT_TIMESTAMP
         WHERE id = $2
         RETURNING id, name, email, created_at`,
        [name, req.user!.userId],
      );
      if (updated.rows.length === 0) {
        throw new AppError(404, 'User not found.');
      }
      const u = updated.rows[0];
      sendSuccess(res, 'Profile updated successfully', {
        user: {
          id: u.id,
          user_id: u.id,
          name: u.name,
          full_name: u.name,
          email: u.email,
          created_at: u.created_at,
        },
      });
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/stats',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const userId = req.user!.userId;
      const [countsRes, topMoodRes] = await Promise.all([
        query<{
          playlists_count: string;
          favorites_count: string;
          library_count: string;
          history_songs_count: string;
          total_plays: string;
          total_duration_played: string;
          emotion_scans_count: string;
          total_mood_logs_count: string;
        }>(
          `SELECT
             (SELECT COUNT(*)::text FROM playlists WHERE user_id = $1) AS playlists_count,
             (SELECT COUNT(*)::text FROM favorites WHERE user_id = $1) AS favorites_count,
             (SELECT COUNT(*)::text FROM user_library WHERE user_id = $1) AS library_count,
             (SELECT COUNT(*)::text FROM listening_history WHERE user_id = $1) AS history_songs_count,
             (SELECT COALESCE(SUM(play_count), 0)::text FROM listening_history WHERE user_id = $1) AS total_plays,
             (SELECT COALESCE(SUM(duration_played), 0)::text FROM listening_history WHERE user_id = $1) AS total_duration_played,
             (SELECT COUNT(*)::text FROM emotion_logs WHERE user_id = $1 AND source = 'face') AS emotion_scans_count,
             (SELECT COUNT(*)::text FROM emotion_logs WHERE user_id = $1) AS total_mood_logs_count`,
          [userId],
        ),
        query<{ mood_label: string; score: string }>(
          `SELECT mood_label, SUM(weight)::text AS score
           FROM (
             SELECT mood_category AS mood_label, SUM(play_count) AS weight
             FROM listening_history
             WHERE user_id = $1 AND mood_category IS NOT NULL AND mood_category <> 'General'
             GROUP BY mood_category
             UNION ALL
             SELECT INITCAP(detected_emotion) AS mood_label, COUNT(*) AS weight
             FROM emotion_logs
             WHERE user_id = $1
             GROUP BY INITCAP(detected_emotion)
           ) combined
           GROUP BY mood_label
           ORDER BY SUM(weight) DESC
           LIMIT 1`,
          [userId],
        ),
      ]);

      const c = countsRes.rows[0];
      sendSuccess(res, 'User statistics retrieved', {
        stats: {
          playlistsCount: parseInt(c?.playlists_count ?? '0', 10),
          favoritesCount: parseInt(c?.favorites_count ?? '0', 10),
          libraryCount: parseInt(c?.library_count ?? '0', 10),
          historySongsCount: parseInt(c?.history_songs_count ?? '0', 10),
          totalPlays: parseInt(c?.total_plays ?? '0', 10),
          totalDurationPlayedSeconds: parseInt(c?.total_duration_played ?? '0', 10),
          emotionScansCount: parseInt(c?.emotion_scans_count ?? '0', 10),
          totalMoodLogsCount: parseInt(c?.total_mood_logs_count ?? '0', 10),
          topMood: topMoodRes.rows[0]?.mood_label ?? null,
        },
      });
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/preferences',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const resRow = await query<{
        auto_play_next: boolean;
        audio_notifications: boolean;
        updated_at: Date;
      }>(
        `INSERT INTO user_preferences (user_id)
         VALUES ($1)
         ON CONFLICT (user_id) DO UPDATE SET user_id = EXCLUDED.user_id
         RETURNING auto_play_next, audio_notifications, updated_at`,
        [req.user!.userId],
      );
      const pref = resRow.rows[0];
      sendSuccess(res, 'Preferences retrieved', {
        preferences: {
          autoPlayNext: pref.auto_play_next,
          audioNotifications: pref.audio_notifications,
          updatedAt: pref.updated_at,
        },
      });
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/preferences',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = (req.body ?? {}) as {
        autoPlayNext?: unknown;
        audioNotifications?: unknown;
      };
      if (
        body.autoPlayNext !== undefined &&
        typeof body.autoPlayNext !== 'boolean'
      ) {
        throw new AppError(400, 'autoPlayNext must be a boolean.');
      }
      if (
        body.audioNotifications !== undefined &&
        typeof body.audioNotifications !== 'boolean'
      ) {
        throw new AppError(400, 'audioNotifications must be a boolean.');
      }

      const existing = await query<{
        auto_play_next: boolean;
        audio_notifications: boolean;
      }>(
        `INSERT INTO user_preferences (user_id)
         VALUES ($1)
         ON CONFLICT (user_id) DO UPDATE SET user_id = EXCLUDED.user_id
         RETURNING auto_play_next, audio_notifications`,
        [req.user!.userId],
      );
      const curr = existing.rows[0];
      const nextAutoPlay =
        typeof body.autoPlayNext === 'boolean'
          ? body.autoPlayNext
          : curr.auto_play_next;
      const nextAudioNotif =
        typeof body.audioNotifications === 'boolean'
          ? body.audioNotifications
          : curr.audio_notifications;

      const updated = await query<{
        auto_play_next: boolean;
        audio_notifications: boolean;
        updated_at: Date;
      }>(
        `UPDATE user_preferences
         SET auto_play_next = $1, audio_notifications = $2, updated_at = CURRENT_TIMESTAMP
         WHERE user_id = $3
         RETURNING auto_play_next, audio_notifications, updated_at`,
        [nextAutoPlay, nextAudioNotif, req.user!.userId],
      );
      const pref = updated.rows[0];
      sendSuccess(res, 'Preferences updated', {
        preferences: {
          autoPlayNext: pref.auto_play_next,
          audioNotifications: pref.audio_notifications,
          updatedAt: pref.updated_at,
        },
      });
    } catch (err) {
      next(err);
    }
  },
);

export default router;

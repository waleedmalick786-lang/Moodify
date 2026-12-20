import { Router } from 'express';
import { query } from '../db/pool';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth.middleware';
import { AppError } from '../middleware/error.middleware';
import { musicSearchRateLimiter } from '../middleware/rateLimit.middleware';
import { archiveAudioService, AuthorizedAudioResult } from '../services/archiveAudio.service';
import {
  getYoutubeResultMeta,
  youtubeService,
  YoutubeSongResult,
} from '../services/youtube.service';
import { buildYoutubeUnavailableStatus } from '../utils/musicFallback';
import { sendSuccess } from '../utils/response';
import { formatSongResponse } from '../utils/songUpsert';

const router = Router();

router.get(
  ['/trending', '/popular'],
  requireAuth,
  musicSearchRateLimiter,
  async (_req, res, next) => {
    try {
      const [ytResult, ccResult] = await Promise.allSettled([
        youtubeService.getPopularMusicSongs(12),
        archiveAudioService.searchPlayableTracks('upbeat', 6, 'Happy'),
      ]);

      const ytPopular =
        ytResult.status === 'fulfilled' ? ytResult.value : [];
      const ccTracks =
        ccResult.status === 'fulfilled' ? ccResult.value : [];

      if (ytResult.status === 'rejected' && ccTracks.length === 0) {
        throw ytResult.reason;
      }

      if (ytResult.status === 'rejected') {
        const status = buildYoutubeUnavailableStatus(ytResult.reason);
        sendSuccess(res, 'Playable Internet Archive audio retrieved', {
          source: 'archive_creative_commons',
          label: 'Playable In-App Audio (YouTube Unavailable)',
          discoveryOrigin: 'archive_fallback',
          songs: ccTracks,
          ...status,
        });
        return;
      }

      const ytMeta = getYoutubeResultMeta(ytPopular);
      const ytStatus = ytMeta?.origin ?? 'fresh';
      const discoveryOrigin =
        ytStatus === 'stale_cache'
          ? 'youtube_stale_cache'
          : ytStatus === 'cached'
            ? 'youtube_cached'
            : 'youtube_fresh';

      sendSuccess(res, 'Popular music retrieved', {
        source: 'youtube_most_popular',
        label: 'Popular on YouTube Music',
        songs: [...ytPopular, ...ccTracks],
        youtubeAvailable: true,
        youtubeStatus: ytStatus,
        discoveryOrigin,
        ...(ytMeta?.googleReason ? { youtubeErrorReason: ytMeta.googleReason } : {}),
        ...(ytMeta?.warning ? { warning: ytMeta.warning } : {}),
      });
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/search',
  requireAuth,
  musicSearchRateLimiter,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const q = String(req.query.q ?? '').trim();
      if (!q) {
        sendSuccess(res, 'Music search completed', { songs: [] });
        return;
      }

      const likePattern = `%${q}%`;
      const libRes = await query<{
        library_id: string;
        mood_category: string;
        moods: string[] | null;
        audio_path: string | null;
        play_count: number;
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
        embeddable?: boolean;
      }>(
        `SELECT
           ul.library_id, ul.mood_category, ul.moods, ul.audio_path, ul.play_count,
           s.id AS song_id, s.provider, s.provider_track_id, s.youtube_video_id,
           s.title, s.artist, s.artwork_url, s.duration, s.watch_url, s.genre,
           COALESCE(s.embeddable, TRUE) AS embeddable
         FROM user_library ul
         INNER JOIN songs s ON s.id = ul.song_id
         WHERE ul.user_id = $1
           AND (s.title ILIKE $2 OR s.artist ILIKE $2)
         ORDER BY ul.play_count DESC, ul.last_played_at DESC
         LIMIT 10`,
        [req.user!.userId, likePattern],
      );

      const savedSongs = libRes.rows.map((r) =>
        formatSongResponse(r, {
          libraryId: r.library_id,
          audioPath: r.audio_path,
          moodCategory: r.mood_category,
          moods: r.moods,
          playCount: r.play_count,
        }),
      );

      // Avoid burning YouTube quota if >= 3 saved tracks already satisfy query
      // unless caller explicitly asks for remote results (`remote=true`).
      if (savedSongs.length >= 3 && req.query.remote !== 'true') {
        sendSuccess(res, 'Music search completed from your library', {
          fromLibrary: true,
          discoveryOrigin: 'user_library',
          youtubeAvailable: true,
          youtubeStatus: 'cached',
          songs: savedSongs,
        });
        return;
      }

      const [ytResult, ccResult] = await Promise.allSettled([
        youtubeService.searchSongs(q, 16),
        archiveAudioService.searchPlayableTracks(q, 6),
      ]);

      const ytSongs = ytResult.status === 'fulfilled' ? ytResult.value : [];
      const ccSongs = ccResult.status === 'fulfilled' ? ccResult.value : [];

      const seen = new Set<string>(
        savedSongs.map((s) => s.youtubeVideoId ?? s.streamUrl ?? s.id),
      );
      const merged: Array<
        | ReturnType<typeof formatSongResponse>
        | YoutubeSongResult
        | AuthorizedAudioResult
      > = [...savedSongs];
      for (const s of [...ytSongs, ...ccSongs]) {
        const key = (s.source === 'youtube' ? s.youtubeVideoId : s.streamUrl) ?? s.id;
        if (!seen.has(key)) {
          seen.add(key);
          merged.push(s);
        }
      }

      if (
        ytResult.status === 'rejected' &&
        ccResult.status === 'rejected' &&
        merged.length === 0
      ) {
        throw ytResult.reason;
      }

      if (ytResult.status === 'rejected') {
        const status = buildYoutubeUnavailableStatus(ytResult.reason);
        sendSuccess(res, 'Search completed with fallback audio tracks', {
          songs: merged,
          discoveryOrigin: 'archive_fallback',
          ...status,
        });
        return;
      }

      const ytMeta = getYoutubeResultMeta(ytSongs);
      const ytStatus = ytMeta?.origin ?? 'fresh';
      const discoveryOrigin =
        ytStatus === 'stale_cache'
          ? 'youtube_stale_cache'
          : ytStatus === 'cached'
            ? 'youtube_cached'
            : 'youtube_fresh';

      sendSuccess(res, 'Music search completed', {
        songs: merged,
        youtubeAvailable: true,
        youtubeStatus: ytStatus,
        discoveryOrigin,
        ...(ytMeta?.googleReason ? { youtubeErrorReason: ytMeta.googleReason } : {}),
        ...(ytMeta?.warning ? { warning: ytMeta.warning } : {}),
      });
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/playable',
  requireAuth,
  musicSearchRateLimiter,
  async (req, res, next) => {
    try {
      const q = String(req.query.q ?? 'chill').trim();
      const mood = typeof req.query.mood === 'string' ? req.query.mood : undefined;
      const songs = await archiveAudioService.searchPlayableTracks(q, 10, mood);
      sendSuccess(res, 'Authorized CC tracks retrieved', {
        songs,
        discoveryOrigin: 'archive_fallback',
      });
    } catch (err) {
      next(err);
    }
  },
);

router.get('/:id/stream', requireAuth, async (req, res, next) => {
  try {
    const id = String(req.params.id ?? '').trim();
    const resRow = await query<{
      provider: string;
      provider_track_id: string;
    }>('SELECT provider, provider_track_id FROM songs WHERE id = $1 LIMIT 1', [
      id,
    ]);
    if (resRow.rows.length === 0) {
      throw new AppError(404, 'Track not found.');
    }
    const row = resRow.rows[0];
    if (row.provider === 'youtube') {
      throw new AppError(
        400,
        'YouTube tracks must play through the official YouTube embedded player, not audio extraction.',
      );
    }
    sendSuccess(res, 'Authorized stream resolved', {
      streamUrl: row.provider_track_id,
    });
  } catch (err) {
    next(err);
  }
});

router.get('/:id', requireAuth, async (req, res, next) => {
  try {
    const id = String(req.params.id ?? '').trim();
    if (!id) {
      throw new AppError(400, 'Song identifier is required.');
    }

    const dbRes = await query<{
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
      embeddable: boolean;
    }>(
      `SELECT id, provider, provider_track_id, youtube_video_id, title, artist,
              artwork_url, duration, watch_url, genre, COALESCE(embeddable, TRUE) AS embeddable
       FROM songs
       WHERE id = $1 OR provider_track_id = $1 OR youtube_video_id = $1
       LIMIT 1`,
      [id],
    );

    if (dbRes.rows.length > 0) {
      const row = dbRes.rows[0];
      // For YouTube tracks in DB, refresh live embeddability if needed (1 unit cached 60m).
      if (row.provider === 'youtube' && row.youtube_video_id) {
        const live = await youtubeService.getVideoById(row.youtube_video_id);
        if (live) {
          sendSuccess(res, 'Track metadata retrieved', {
            song: {
              ...formatSongResponse(row),
              embeddable: live.embeddable,
              ...(live.embedRestrictionReason
                ? { embedRestrictionReason: live.embedRestrictionReason }
                : {}),
            },
          });
          return;
        }
      }
      sendSuccess(res, 'Track metadata retrieved', {
        song: formatSongResponse(row),
      });
      return;
    }

    if (/^[a-zA-Z0-9_-]{11}$/.test(id)) {
      const live = await youtubeService.getVideoById(id);
      if (live) {
        sendSuccess(res, 'YouTube track metadata retrieved', { song: live });
        return;
      }
    }

    throw new AppError(404, 'Track not found.');
  } catch (err) {
    next(err);
  }
});

export default router;

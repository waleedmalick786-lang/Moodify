import { Router } from 'express';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { SongMetadataInput } from '../services/favorite.service';
import { playlistService } from '../services/playlist.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.get('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const data = await playlistService.getUserPlaylists(req.user!.userId);
    sendSuccess(res, 'Playlists retrieved successfully', data);
  } catch (err) {
    next(err);
  }
});

router.post('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const data = await playlistService.createPlaylist(
      req.user!.userId,
      (req.body ?? {}) as { name?: string; coverUrl?: string },
    );
    sendSuccess(res, 'Playlist created successfully', data, 201);
  } catch (err) {
    next(err);
  }
});

router.get('/:id', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const data = await playlistService.getPlaylistById(
      req.user!.userId,
      String(req.params.id),
    );
    sendSuccess(res, 'Playlist details retrieved', data);
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/:id',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await playlistService.updatePlaylist(
        req.user!.userId,
        String(req.params.id),
        (req.body ?? {}) as { name?: string; description?: string; coverUrl?: string },
      );
      sendSuccess(res, 'Playlist updated successfully', data);
    } catch (err) {
      next(err);
    }
  },
);

router.patch(
  '/:id/reorder',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = (req.body ?? {}) as { songIds?: string[] };
      const data = await playlistService.reorderSongs(
        req.user!.userId,
        String(req.params.id),
        body.songIds ?? [],
      );
      sendSuccess(res, 'Playlist reordered successfully', data);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/:id/songs',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const body = (req.body ?? {}) as SongMetadataInput & { songId?: string };
      const data = await playlistService.addSong(
        req.user!.userId,
        String(req.params.id),
        body.songId ?? body.youtubeVideoId ?? '',
        body,
      );
      sendSuccess(res, 'Song added to playlist', data, 201);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/:id/songs/:songId',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await playlistService.removeSong(
        req.user!.userId,
        String(req.params.id),
        String(req.params.songId),
      );
      sendSuccess(res, 'Song removed from playlist', data);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/:id',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await playlistService.deletePlaylist(
        req.user!.userId,
        String(req.params.id),
      );
      sendSuccess(res, 'Playlist deleted successfully', data);
    } catch (err) {
      next(err);
    }
  },
);

export default router;

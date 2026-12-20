import { Router } from 'express';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { favoriteService, SongMetadataInput } from '../services/favorite.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.get('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const data = await favoriteService.getFavorites(req.user!.userId);
    sendSuccess(res, 'Favourites retrieved successfully', data);
  } catch (err) {
    next(err);
  }
});

router.post(
  '/:songId',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await favoriteService.addFavorite(
        req.user!.userId,
        String(req.params.songId),
        (req.body ?? {}) as SongMetadataInput,
      );
      sendSuccess(res, 'Song added to favourites', data, 201);
    } catch (err) {
      next(err);
    }
  },
);

router.delete(
  '/:songId',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await favoriteService.removeFavorite(
        req.user!.userId,
        String(req.params.songId),
      );
      sendSuccess(res, 'Favourite updated', data);
    } catch (err) {
      next(err);
    }
  },
);

export default router;

import { Router } from 'express';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { musicSearchRateLimiter } from '../middleware/rateLimit.middleware';
import { recommendationService } from '../services/recommendation.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.post(
  '/',
  requireAuth,
  musicSearchRateLimiter,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await recommendationService.recommend(
        req.user!.userId,
        req.body ?? {},
      );
      sendSuccess(res, 'Recommendations retrieved successfully', data);
    } catch (err) {
      next(err);
    }
  },
);

export default router;

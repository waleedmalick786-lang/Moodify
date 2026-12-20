import { Router } from 'express';
import { MANUAL_MOOD_MAP, normalizeManualMood } from '../config/moods';
import { AuthenticatedRequest, requireAuth } from '../middleware/auth.middleware';
import { AppError } from '../middleware/error.middleware';
import { musicSearchRateLimiter } from '../middleware/rateLimit.middleware';
import { recommendationService } from '../services/recommendation.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.get('/', (_req, res) => {
  const moods = Object.values(MANUAL_MOOD_MAP).map((m) => ({
    name: m.category,
    description: m.description,
    keywords: m.keywords,
  }));
  sendSuccess(res, 'Supported moods retrieved', { moods });
});

router.get(
  '/:mood/songs',
  requireAuth,
  musicSearchRateLimiter,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const moodParam = String(req.params.mood ?? '').trim();
      const normalized = normalizeManualMood(moodParam);
      if (!normalized) {
        throw new AppError(
          400,
          'Unsupported mood. Supported moods: Happy, Sad, Relaxed, Energetic, Romantic, Chill.',
        );
      }
      const genre =
        typeof req.query.genre === 'string' && req.query.genre.trim().length > 0
          ? req.query.genre.trim()
          : undefined;
      const data = await recommendationService.recommend(req.user!.userId, {
        source: 'manual',
        mood: normalized.category,
        ...(genre ? { genre } : {}),
      });
      sendSuccess(res, `${normalized.category} songs retrieved`, data);
    } catch (err) {
      next(err);
    }
  },
);

export default router;

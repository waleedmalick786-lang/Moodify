import { Router } from 'express';
import multer from 'multer';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { AppError } from '../middleware/error.middleware';
import { emotionService } from '../services/emotion.service';
import { vitService } from '../services/vit.service';
import { sendSuccess } from '../utils/response';

const router = Router();

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!file.mimetype.startsWith('image/')) {
      cb(new AppError(400, 'Only image files are allowed for emotion detection.'));
      return;
    }
    cb(null, true);
  },
});

router.post(
  '/detect',
  requireAuth,
  upload.single('file'),
  async (req: AuthenticatedRequest, res, next) => {
    try {
      if (!req.file?.buffer) {
        throw new AppError(400, 'Image file ("file") is required.');
      }
      const prediction = await vitService.classifyBuffer(req.file.buffer);
      // Buffer is discarded as soon as request completes (never written to disk).
      const saved = await emotionService.logEmotion(
        req.user!.userId,
        prediction.expression,
        prediction.confidence,
        'face',
      );
      sendSuccess(
        res,
        'Emotion detected and logged successfully',
        {
          ...saved,
          expression: prediction.expression,
          moodCategory: prediction.moodCategory,
          lowConfidence: prediction.confidence < 0.5,
          allScores: prediction.allScores,
        },
        201,
      );
    } catch (err) {
      next(err);
    }
  },
);

router.post('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const body = (req.body ?? {}) as {
      emotion?: string;
      confidence?: number;
      source?: string;
    };
    const src = body.source === 'manual' ? 'manual' : 'face';
    const saved = await emotionService.logEmotion(
      req.user!.userId,
      body.emotion ?? '',
      body.confidence,
      src,
    );
    sendSuccess(res, 'Emotion log saved', saved, 201);
  } catch (err) {
    next(err);
  }
});

router.get(
  '/history',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const page = parseInt(String(req.query.page ?? '1'), 10) || 1;
      const limit = parseInt(String(req.query.limit ?? '20'), 10) || 20;
      const data = await emotionService.getHistory(
        req.user!.userId,
        page,
        limit,
      );
      sendSuccess(res, 'Emotion history retrieved', data);
    } catch (err) {
      next(err);
    }
  },
);

export default router;

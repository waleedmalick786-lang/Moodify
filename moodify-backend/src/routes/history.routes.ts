import { Router } from 'express';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { historyService } from '../services/history.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.post('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const data = await historyService.recordPlay(
      req.user!.userId,
      req.body ?? {},
    );
    sendSuccess(res, 'Listening history recorded', data, 201);
  } catch (err) {
    next(err);
  }
});

router.get('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const page = parseInt(String(req.query.page ?? '1'), 10) || 1;
    const limit = parseInt(String(req.query.limit ?? '20'), 10) || 20;
    const data = await historyService.getHistory(req.user!.userId, page, limit);
    sendSuccess(res, 'Listening history retrieved', data);
  } catch (err) {
    next(err);
  }
});

export default router;

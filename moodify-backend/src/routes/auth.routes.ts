import { Router } from 'express';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { authRateLimiter } from '../middleware/rateLimit.middleware';
import { authService } from '../services/auth.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.post('/register', authRateLimiter, async (req, res, next) => {
  try {
    const data = await authService.register(req.body ?? {});
    sendSuccess(res, 'User registered successfully', data, 201);
  } catch (err) {
    next(err);
  }
});

router.post('/login', authRateLimiter, async (req, res, next) => {
  try {
    const data = await authService.login(req.body ?? {});
    sendSuccess(res, 'Login successful', data, 200);
  } catch (err) {
    next(err);
  }
});

router.get('/me', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const user = await authService.getMe(req.user!.userId);
    sendSuccess(res, 'Authenticated user profile retrieved', { user });
  } catch (err) {
    next(err);
  }
});

export default router;

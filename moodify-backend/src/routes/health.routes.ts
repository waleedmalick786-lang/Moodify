import { Router } from 'express';
import { env } from '../config/env';
import { query } from '../db/pool';
import { sendSuccess } from '../utils/response';

const router = Router();

router.get('/', async (_req, res) => {
  let dbStatus: 'connected' | 'unreachable' = 'connected';
  try {
    await query('SELECT 1');
  } catch {
    dbStatus = 'unreachable';
  }

  const healthy = dbStatus === 'connected';
  if (!healthy) {
    res.status(503).json({
      success: false,
      message: 'Database health check failed.',
      data: {
        status: 'degraded',
        service: 'moodify-express-backend',
        database: dbStatus,
        timestamp: new Date().toISOString(),
      },
    });
    return;
  }

  sendSuccess(res, 'Moodify Express API is healthy', {
    status: 'ok',
    service: 'moodify-express-backend',
    database: dbStatus,
    youtubeConfigured: env.youtubeApiKey.length > 0,
    timestamp: new Date().toISOString(),
  });
});

export default router;

import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import swaggerUi from 'swagger-ui-express';
import { env } from './config/env';
import { openApiSpec } from './docs/openapi';
import { errorMiddleware } from './middleware/error.middleware';
import { globalRateLimiter } from './middleware/rateLimit.middleware';
import authRoutes from './routes/auth.routes';
import emotionsRoutes from './routes/emotions.routes';
import favoritesRoutes from './routes/favorites.routes';
import healthRoutes from './routes/health.routes';
import historyRoutes from './routes/history.routes';
import libraryRoutes from './routes/library.routes';
import moodsRoutes from './routes/moods.routes';
import musicRoutes from './routes/music.routes';
import playlistsRoutes from './routes/playlists.routes';
import recommendationsRoutes from './routes/recommendations.routes';
import usersRoutes from './routes/users.routes';
import { sendError } from './utils/response';

export function createApp() {
  const app = express();
  app.set('trust proxy', 1);

  app.use(helmet());
  app.use(
    cors({
      origin:
        env.nodeEnv === 'production'
          ? env.corsOrigins
          : env.corsOrigins.length > 0
            ? env.corsOrigins
            : true,
      credentials: true,
    }),
  );
  app.use(express.json({ limit: '1mb' }));
  app.use(globalRateLimiter);

  if (env.nodeEnv !== 'production') {
    app.use('/api/docs', swaggerUi.serve, swaggerUi.setup(openApiSpec));
  }

  app.use('/api/health', healthRoutes);
  app.use('/api/auth', authRoutes);
  app.use('/api/moods', moodsRoutes);
  app.use('/api/emotions', emotionsRoutes);
  app.use('/api/recommendations', recommendationsRoutes);
  app.use('/api/music', musicRoutes);
  app.use('/api/library', libraryRoutes);
  app.use('/api/history', historyRoutes);
  app.use('/api/favorites', favoritesRoutes);
  app.use('/api/playlists', playlistsRoutes);
  app.use('/api/users', usersRoutes);

  app.use((_req, res) => {
    sendError(res, 'Route not found.', 404);
  });

  app.use(errorMiddleware);
  return app;
}

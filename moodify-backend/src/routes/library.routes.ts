import { Router } from 'express';
import * as fs from 'fs';
import {
  AuthenticatedRequest,
  requireAuth,
} from '../middleware/auth.middleware';
import { libraryService } from '../services/library.service';
import { sendSuccess } from '../utils/response';

const router = Router();

router.get('/', requireAuth, async (req: AuthenticatedRequest, res, next) => {
  try {
    const mood =
      typeof req.query.mood === 'string' ? req.query.mood : undefined;
    const data = await libraryService.getLibrary(req.user!.userId, mood);
    sendSuccess(res, 'Library retrieved successfully', data);
  } catch (err) {
    next(err);
  }
});

router.post(
  '/save-played',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await libraryService.savePlayedTrack(
        req.user!.userId,
        req.body ?? {},
      );
      sendSuccess(res, 'Played track saved to library and history', data, 200);
    } catch (err) {
      next(err);
    }
  },
);

router.post(
  '/download',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const data = await libraryService.downloadAuthorizedTrack(
        req.user!.userId,
        req.body ?? {},
      );
      sendSuccess(res, 'Track downloaded and saved to library', data, 201);
    } catch (err) {
      next(err);
    }
  },
);

router.get(
  '/:libraryId/stream',
  requireAuth,
  async (req: AuthenticatedRequest, res, next) => {
    try {
      const libraryId = String(req.params.libraryId);
      const { filePath, fileSize, mimeType } =
        await libraryService.getStreamableAudio(req.user!.userId, libraryId);

      const range = req.headers.range;
      if (range) {
        const parts = range.replace(/bytes=/, '').split('-');
        const start = parseInt(parts[0], 10);
        const end = parts[1] ? parseInt(parts[1], 10) : fileSize - 1;

        if (
          Number.isNaN(start) ||
          Number.isNaN(end) ||
          start < 0 ||
          end >= fileSize ||
          start > end
        ) {
          res.status(416).set('Content-Range', `bytes */${fileSize}`).end();
          return;
        }

        const chunkSize = end - start + 1;
        res.writeHead(206, {
          'Content-Range': `bytes ${start}-${end}/${fileSize}`,
          'Accept-Ranges': 'bytes',
          'Content-Length': chunkSize,
          'Content-Type': mimeType,
        });
        fs.createReadStream(filePath, { start, end }).pipe(res);
        return;
      }

      res.writeHead(200, {
        'Content-Length': fileSize,
        'Content-Type': mimeType,
        'Accept-Ranges': 'bytes',
      });
      fs.createReadStream(filePath).pipe(res);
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
      const data = await libraryService.removeLibraryItem(
        req.user!.userId,
        String(req.params.id),
      );
      sendSuccess(res, 'Library item removed', data);
    } catch (err) {
      next(err);
    }
  },
);

export default router;

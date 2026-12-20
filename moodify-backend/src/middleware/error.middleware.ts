import { NextFunction, Request, Response } from 'express';
import { sendError } from '../utils/response';

export class AppError extends Error {
  constructor(
    public readonly statusCode: number,
    message: string,
    public readonly details: Record<string, unknown> = {},
  ) {
    super(message);
    this.name = 'AppError';
  }
}

export function errorMiddleware(
  err: unknown,
  _req: Request,
  res: Response,
  _next: NextFunction,
): void {
  if (err instanceof AppError) {
    sendError(res, err.message, err.statusCode, err.details);
    return;
  }

  if (err instanceof SyntaxError && 'body' in err) {
    sendError(res, 'Malformed JSON request body.', 400);
    return;
  }

  if (
    typeof err === 'object' &&
    err !== null &&
    'code' in err &&
    (err as { code?: string }).code === 'LIMIT_FILE_SIZE'
  ) {
    sendError(res, 'Uploaded image exceeds the 5 MB limit.', 400, {
      code: 'LIMIT_FILE_SIZE',
    });
    return;
  }

  if (
    typeof err === 'object' &&
    err !== null &&
    'code' in err &&
    (err as { code?: string }).code === '23505'
  ) {
    sendError(res, 'Duplicate record conflict.', 409, {
      code: 'DUPLICATE_CONFLICT',
    });
    return;
  }

  if (err instanceof Error) {
    console.error('[Moodify Error]', err.message);
  }

  sendError(res, 'An unexpected server error occurred.', 500);
}

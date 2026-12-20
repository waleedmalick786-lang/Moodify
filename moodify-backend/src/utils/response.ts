import { Response } from 'express';

export function sendSuccess<T>(
  res: Response,
  message: string,
  data: T,
  statusCode = 200,
): Response {
  return res.status(statusCode).json({
    success: true,
    message,
    data,
  });
}

export function sendError(
  res: Response,
  message: string,
  statusCode = 400,
  error: Record<string, unknown> = {},
): Response {
  return res.status(statusCode).json({
    success: false,
    message,
    error,
  });
}

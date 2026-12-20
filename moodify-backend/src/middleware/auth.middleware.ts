import { NextFunction, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { env } from '../config/env';
import { query } from '../db/pool';
import { sendError } from '../utils/response';

export interface AuthUserPayload {
  userId: string;
  email: string;
}

export interface AuthenticatedRequest extends Request {
  user?: AuthUserPayload;
}

export async function requireAuth(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const header = req.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) {
    sendError(res, 'Authentication token is missing.', 401);
    return;
  }

  const token = header.slice(7).trim();
  if (!token) {
    sendError(res, 'Authentication token is missing.', 401);
    return;
  }

  try {
    const decoded = jwt.verify(token, env.jwtSecret) as {
      sub?: string;
      email?: string;
    };
    if (!decoded.sub) {
      sendError(res, 'Invalid authentication token.', 401);
      return;
    }

    const result = await query<{ id: string; email: string }>(
      'SELECT id, email FROM users WHERE id = $1 LIMIT 1',
      [decoded.sub],
    );
    if (result.rows.length === 0) {
      sendError(res, 'User account no longer exists.', 401);
      return;
    }

    req.user = {
      userId: result.rows[0].id,
      email: result.rows[0].email,
    };
    next();
  } catch {
    sendError(res, 'Invalid or expired authentication token.', 401);
  }
}

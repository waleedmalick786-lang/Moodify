import bcrypt from 'bcryptjs';
import { randomUUID } from 'crypto';
import jwt from 'jsonwebtoken';
import { env } from '../config/env';
import { query } from '../db/pool';
import { AppError } from '../middleware/error.middleware';

export interface SafeUser {
  id: string;
  user_id: string;
  name: string;
  full_name: string;
  email: string;
  created_at: Date;
}

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export class AuthService {
  private static readonly SALT_ROUNDS = 12;

  async register(input: {
    name?: string;
    fullName?: string;
    email?: string;
    password?: string;
  }): Promise<{ accessToken: string; token: string; user: SafeUser }> {
    const rawName = (input.fullName ?? input.name ?? '').trim();
    const email = (input.email ?? '').trim().toLowerCase();
    const password = input.password ?? '';

    if (rawName.length < 2 || rawName.length > 80) {
      throw new AppError(400, 'Full name must be between 2 and 80 characters.');
    }
    if (!EMAIL_REGEX.test(email)) {
      throw new AppError(400, 'Please provide a valid email address.');
    }
    if (password.length < 6 || password.length > 128) {
      throw new AppError(400, 'Password must be between 6 and 128 characters.');
    }

    const existing = await query<{ id: string }>(
      'SELECT id FROM users WHERE email = $1 LIMIT 1',
      [email],
    );
    if (existing.rows.length > 0) {
      throw new AppError(409, 'An account with this email already exists.');
    }

    const passwordHash = await bcrypt.hash(password, AuthService.SALT_ROUNDS);
    const id = randomUUID();

    const inserted = await query<{
      id: string;
      name: string;
      email: string;
      created_at: Date;
    }>(
      `INSERT INTO users (id, name, email, password_hash, created_at, updated_at)
       VALUES ($1, $2, $3, $4, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
       RETURNING id, name, email, created_at`,
      [id, rawName, email, passwordHash],
    );

    const row = inserted.rows[0];
    const user = this.toSafeUser(row);
    const token = this.signToken(row.id, row.email);
    return { accessToken: token, token, user };
  }

  async login(input: {
    email?: string;
    password?: string;
  }): Promise<{ accessToken: string; token: string; user: SafeUser }> {
    const email = (input.email ?? '').trim().toLowerCase();
    const password = input.password ?? '';

    if (!EMAIL_REGEX.test(email) || password.length < 6) {
      throw new AppError(400, 'Valid email and password are required.');
    }

    const result = await query<{
      id: string;
      name: string;
      email: string;
      password_hash: string;
      created_at: Date;
    }>(
      'SELECT id, name, email, password_hash, created_at FROM users WHERE email = $1 LIMIT 1',
      [email],
    );

    if (result.rows.length === 0) {
      throw new AppError(401, 'Invalid email or password.');
    }

    const row = result.rows[0];
    const valid = await bcrypt.compare(password, row.password_hash);
    if (!valid) {
      throw new AppError(401, 'Invalid email or password.');
    }

    const user = this.toSafeUser(row);
    const token = this.signToken(row.id, row.email);
    return { accessToken: token, token, user };
  }

  async getMe(userId: string): Promise<SafeUser> {
    const result = await query<{
      id: string;
      name: string;
      email: string;
      created_at: Date;
    }>(
      'SELECT id, name, email, created_at FROM users WHERE id = $1 LIMIT 1',
      [userId],
    );
    if (result.rows.length === 0) {
      throw new AppError(401, 'User session not found.');
    }
    return this.toSafeUser(result.rows[0]);
  }

  private signToken(userId: string, email: string): string {
    return jwt.sign({ sub: userId, email }, env.jwtSecret, {
      expiresIn: env.jwtExpiresIn as jwt.SignOptions['expiresIn'],
    });
  }

  private toSafeUser(row: {
    id: string;
    name: string;
    email: string;
    created_at: Date;
  }): SafeUser {
    return {
      id: row.id,
      user_id: row.id,
      name: row.name,
      full_name: row.name,
      email: row.email,
      created_at: row.created_at,
    };
  }
}

export const authService = new AuthService();

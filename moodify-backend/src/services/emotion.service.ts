import { randomUUID } from 'crypto';
import { normalizeExpression } from '../config/moods';
import { query } from '../db/pool';
import { AppError } from '../middleware/error.middleware';

export class EmotionService {
  async hasRecentDuplicateFaceLog(
    userId: string,
    emotion: string,
    confidence: number,
  ): Promise<boolean> {
    const res = await query<{ exists_flag: boolean }>(
      `SELECT EXISTS (
         SELECT 1 FROM emotion_logs
         WHERE user_id = $1
           AND source = 'face'
           AND LOWER(detected_emotion) = LOWER($2)
           AND confidence IS NOT NULL
           AND ABS(confidence - $3) < 0.0001
           AND created_at >= CURRENT_TIMESTAMP - INTERVAL '120 seconds'
       ) AS exists_flag`,
      [userId, emotion, confidence],
    );
    return res.rows[0]?.exists_flag === true;
  }

  async logEmotion(
    userId: string,
    emotionInput: string,
    confidence?: number | null,
    source: 'face' | 'manual' = 'face',
  ) {
    const trimmed = (emotionInput ?? '').trim();
    if (!trimmed) {
      throw new AppError(400, 'emotion is required.');
    }

    if (source === 'face') {
      const valid = normalizeExpression(trimmed);
      if (!valid) {
        throw new AppError(
          400,
          'Unsupported expression. Supported labels: angry, disgust, fear, happy, neutral, sad, surprise.',
        );
      }
    }

    if (
      confidence !== undefined &&
      confidence !== null &&
      (typeof confidence !== 'number' ||
        Number.isNaN(confidence) ||
        confidence < 0 ||
        confidence > 1)
    ) {
      throw new AppError(400, 'confidence must be between 0 and 1.');
    }

    const logId = randomUUID();
    const res = await query<{
      log_id: string;
      user_id: string;
      detected_emotion: string;
      confidence: number | null;
      source: string;
      created_at: Date;
    }>(
      `INSERT INTO emotion_logs (log_id, user_id, detected_emotion, confidence, source, created_at)
       VALUES ($1, $2, $3, $4, $5, CURRENT_TIMESTAMP)
       RETURNING log_id, user_id, detected_emotion, confidence, source, created_at`,
      [logId, userId, trimmed.toLowerCase(), confidence ?? null, source],
    );

    const row = res.rows[0];
    return {
      logId: row.log_id,
      emotion: row.detected_emotion,
      confidence: row.confidence,
      source: row.source,
      createdAt: row.created_at,
    };
  }

  async getHistory(userId: string, page = 1, limit = 20) {
    const safePage = Math.max(1, page);
    const safeLimit = Math.min(100, Math.max(1, limit));
    const offset = (safePage - 1) * safeLimit;

    const [rowsRes, countRes] = await Promise.all([
      query<{
        log_id: string;
        detected_emotion: string;
        confidence: number | null;
        source: string;
        created_at: Date;
      }>(
        `SELECT log_id, detected_emotion, confidence, source, created_at
         FROM emotion_logs
         WHERE user_id = $1
         ORDER BY created_at DESC
         LIMIT $2 OFFSET $3`,
        [userId, safeLimit, offset],
      ),
      query<{ count: string }>(
        'SELECT COUNT(*)::text AS count FROM emotion_logs WHERE user_id = $1',
        [userId],
      ),
    ]);

    return {
      history: rowsRes.rows.map((r) => ({
        logId: r.log_id,
        emotion: r.detected_emotion,
        confidence: r.confidence,
        source: r.source,
        createdAt: r.created_at,
      })),
      page: safePage,
      limit: safeLimit,
      total: parseInt(countRes.rows[0]?.count ?? '0', 10),
    };
  }
}

export const emotionService = new EmotionService();

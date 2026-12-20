-- Stage 3 Non-destructive integrity, embeddability tracking, and user preferences

ALTER TABLE songs
  ADD COLUMN IF NOT EXISTS embeddable BOOLEAN NOT NULL DEFAULT TRUE;

ALTER TABLE songs
  ADD COLUMN IF NOT EXISTS embed_restriction_reason TEXT;

-- Explicit 1-to-1 user preferences synchronized across restarts
CREATE TABLE IF NOT EXISTS user_preferences (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  auto_play_next BOOLEAN NOT NULL DEFAULT TRUE,
  audio_notifications BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Drop redundant duplicate indexes safely (keep primary keys and unique indexes intact)
DROP INDEX IF EXISTS listening_history_user_id_played_at_idx;
DROP INDEX IF EXISTS user_library_user_id_mood_category_idx;
DROP INDEX IF EXISTS users_email_idx;

-- Add non-destructive CHECK constraints on duration and confidence ranges if absent
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'emotion_logs_confidence_range'
  ) THEN
    ALTER TABLE emotion_logs
      ADD CONSTRAINT emotion_logs_confidence_range
      CHECK (confidence IS NULL OR (confidence >= 0 AND confidence <= 1));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'listening_history_duration_nonneg'
  ) THEN
    ALTER TABLE listening_history
      ADD CONSTRAINT listening_history_duration_nonneg
      CHECK (duration_played >= 0 AND play_count >= 0);
  END IF;
END $$;

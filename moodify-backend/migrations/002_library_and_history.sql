-- Stage 3-6 Non-destructive schema extensions for Library multi-mood tracking,
-- aggregated listening history, and optional playlist descriptions.

ALTER TABLE user_library
  ADD COLUMN IF NOT EXISTS moods TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[];

ALTER TABLE user_library
  ADD COLUMN IF NOT EXISTS play_count INTEGER NOT NULL DEFAULT 1;

ALTER TABLE user_library
  ADD COLUMN IF NOT EXISTS last_played_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

UPDATE user_library
SET moods = ARRAY[mood_category]
WHERE mood_category IS NOT NULL
  AND mood_category <> 'General'
  AND COALESCE(array_length(moods, 1), 0) = 0;

CREATE INDEX IF NOT EXISTS user_library_user_last_played_idx
  ON user_library(user_id, last_played_at DESC);

ALTER TABLE listening_history
  ADD COLUMN IF NOT EXISTS mood_category TEXT;

ALTER TABLE listening_history
  ADD COLUMN IF NOT EXISTS play_count INTEGER NOT NULL DEFAULT 1;

ALTER TABLE listening_history
  ADD COLUMN IF NOT EXISTS completed BOOLEAN NOT NULL DEFAULT FALSE;

-- Deduplicate listening_history safely (if duplicate (user_id, song_id) rows exist)
-- before adding unique index for aggregated play counts.
DELETE FROM listening_history lh
USING listening_history dup
WHERE lh.user_id = dup.user_id
  AND lh.song_id = dup.song_id
  AND lh.ctid < dup.ctid;

CREATE UNIQUE INDEX IF NOT EXISTS listening_history_user_song_unique
  ON listening_history(user_id, song_id);

ALTER TABLE playlists
  ADD COLUMN IF NOT EXISTS description TEXT;

ALTER TABLE leaderboard_memberships
  ADD COLUMN display_name TEXT NOT NULL DEFAULT 'Koala'
  CHECK (length(display_name) BETWEEN 1 AND 30);

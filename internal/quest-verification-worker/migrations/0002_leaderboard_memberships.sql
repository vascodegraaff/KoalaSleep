PRAGMA foreign_keys = ON;

CREATE TABLE leaderboard_memberships (
  user_id TEXT NOT NULL,
  week_id TEXT NOT NULL,
  tier TEXT NOT NULL CHECK (tier IN ('seedling', 'sprout', 'canopy', 'moonlight')),
  joined_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, week_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX leaderboard_memberships_room_idx
  ON leaderboard_memberships(week_id, tier);

CREATE INDEX leaderboard_memberships_joined_at_idx
  ON leaderboard_memberships(joined_at);

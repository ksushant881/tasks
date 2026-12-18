CREATE TABLE IF NOT EXISTS meta (
  key TEXT PRIMARY KEY,
  value INTEGER NOT NULL
);

INSERT OR IGNORE INTO meta (key, value) VALUES ('rev', 0);
INSERT OR IGNORE INTO meta (key, value) VALUES ('purge_horizon_rev', 0);

CREATE TABLE IF NOT EXISTS reminders (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  due_date TEXT,
  remind_time TEXT,
  completed_at INTEGER,
  deleted INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_reminders_rev ON reminders (rev);
CREATE INDEX IF NOT EXISTS idx_reminders_deleted_updated ON reminders (deleted, updated_at);

CREATE TABLE IF NOT EXISTS habits (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  position INTEGER NOT NULL,
  skip_weekdays TEXT NOT NULL DEFAULT '[]',
  active INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_habits_rev ON habits (rev);

CREATE TABLE IF NOT EXISTS habit_entries (
  date TEXT NOT NULL,
  habit_id TEXT NOT NULL,
  value TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL,
  PRIMARY KEY (date, habit_id)
);

CREATE INDEX IF NOT EXISTS idx_habit_entries_rev ON habit_entries (rev);

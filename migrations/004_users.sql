-- Every row belongs to one user. Rows from before this migration are u1's.
CREATE TABLE reminders_new (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  title TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  due_date TEXT,
  remind_time TEXT,
  completed_at INTEGER,
  deleted INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL,
  someday INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, id)
);
INSERT INTO reminders_new
  SELECT 'u1', id, title, notes, due_date, remind_time, completed_at, deleted, updated_at, rev, someday FROM reminders;
DROP TABLE reminders;
ALTER TABLE reminders_new RENAME TO reminders;
CREATE INDEX idx_reminders_rev ON reminders (user_id, rev);
CREATE INDEX idx_reminders_deleted_updated ON reminders (deleted, updated_at);

CREATE TABLE habits_new (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  position INTEGER NOT NULL,
  skip_weekdays TEXT NOT NULL DEFAULT '[]',
  active INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL,
  PRIMARY KEY (user_id, id)
);
INSERT INTO habits_new
  SELECT 'u1', id, name, kind, position, skip_weekdays, active, updated_at, rev FROM habits;
DROP TABLE habits;
ALTER TABLE habits_new RENAME TO habits;
CREATE INDEX idx_habits_rev ON habits (user_id, rev);

CREATE TABLE habit_entries_new (
  user_id TEXT NOT NULL,
  date TEXT NOT NULL,
  habit_id TEXT NOT NULL,
  value TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL,
  PRIMARY KEY (user_id, date, habit_id)
);
INSERT INTO habit_entries_new
  SELECT 'u1', date, habit_id, value, updated_at, rev FROM habit_entries;
DROP TABLE habit_entries;
ALTER TABLE habit_entries_new RENAME TO habit_entries;
CREATE INDEX idx_habit_entries_rev ON habit_entries (user_id, rev);

CREATE TABLE journal_entries_new (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('journal', 'good_thing')),
  date TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  text TEXT NOT NULL DEFAULT '',
  audio_id TEXT,
  audio_seconds INTEGER,
  transcript_status TEXT NOT NULL DEFAULT 'none' CHECK (transcript_status IN ('none', 'pending', 'done', 'failed')),
  deleted INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, id)
);
INSERT INTO journal_entries_new
  SELECT 'u1', id, kind, date, created_at, text, audio_id, audio_seconds, transcript_status, deleted, updated_at, rev FROM journal_entries;
DROP TABLE journal_entries;
ALTER TABLE journal_entries_new RENAME TO journal_entries;
CREATE INDEX idx_journal_entries_rev ON journal_entries (user_id, rev);
CREATE INDEX idx_journal_entries_date ON journal_entries (user_id, date);

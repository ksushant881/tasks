package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
	"github.com/ksushant881/tasks/migrations"
	_ "modernc.org/sqlite"
)

const (
	tombstoneRetention = 90 * 24 * time.Hour
	futureClockLimit   = 24 * time.Hour
)

// Store wraps the SQLite database used by tasksd.
type Store struct {
	db *sql.DB
}

// Open opens or creates the SQLite database at path, configures pragmas, and runs migrations.
func Open(path string) (*Store, error) {
	db, err := sql.Open("sqlite", path)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	// Single connection prevents SQLITE_BUSY across concurrent writers and keeps memory low.
	db.SetMaxOpenConns(1)

	pragmas := []string{
		"PRAGMA journal_mode=WAL;",
		"PRAGMA busy_timeout=5000;",
		"PRAGMA cache_size=-2000;",
		"PRAGMA foreign_keys=ON;",
	}
	for _, p := range pragmas {
		if _, err := db.Exec(p); err != nil {
			_ = db.Close()
			return nil, fmt.Errorf("exec %q: %w", p, err)
		}
	}

	s := &Store{db: db}
	if err := s.migrate(context.Background()); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("migrate: %w", err)
	}
	return s, nil
}

// Close closes the underlying database connection.
func (s *Store) Close() error {
	return s.db.Close()
}

// Ping verifies database connectivity.
func (s *Store) Ping(ctx context.Context) error {
	return s.db.PingContext(ctx)
}

func (s *Store) migrate(ctx context.Context) error {
	var currentVersion int
	if err := s.db.QueryRowContext(ctx, "PRAGMA user_version;").Scan(&currentVersion); err != nil {
		return fmt.Errorf("read user_version: %w", err)
	}

	entries, err := fs.ReadDir(migrations.FS, ".")
	if err != nil {
		return fmt.Errorf("read migrations dir: %w", err)
	}

	type migration struct {
		version int
		name    string
	}
	var list []migration
	for _, e := range entries {
		if e.IsDir() || !strings.HasSuffix(e.Name(), ".sql") {
			continue
		}
		parts := strings.SplitN(e.Name(), "_", 2)
		v, err := strconv.Atoi(parts[0])
		if err != nil || v <= 0 {
			return fmt.Errorf("invalid migration filename %q", e.Name())
		}
		list = append(list, migration{version: v, name: e.Name()})
	}
	sort.Slice(list, func(i, j int) bool { return list[i].version < list[j].version })

	for _, m := range list {
		if m.version <= currentVersion {
			continue
		}
		sqlBytes, err := fs.ReadFile(migrations.FS, m.name)
		if err != nil {
			return fmt.Errorf("read migration %s: %w", m.name, err)
		}
		tx, err := s.db.BeginTx(ctx, nil)
		if err != nil {
			return fmt.Errorf("begin migration %d: %w", m.version, err)
		}
		if _, err := tx.ExecContext(ctx, string(sqlBytes)); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("apply migration %s: %w", m.name, err)
		}
		if _, err := tx.ExecContext(ctx, fmt.Sprintf("PRAGMA user_version = %d;", m.version)); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("set user_version %d: %w", m.version, err)
		}
		if err := tx.Commit(); err != nil {
			return fmt.Errorf("commit migration %d: %w", m.version, err)
		}
	}
	return nil
}

// PurgeTombstones deletes reminder tombstones older than 90 days and advances purge_horizon_rev.
func (s *Store) PurgeTombstones(ctx context.Context, now time.Time) (int64, error) {
	cutoffMs := now.Add(-tombstoneRetention).UnixMilli()

	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, fmt.Errorf("begin purge tx: %w", err)
	}
	defer func() { _ = tx.Rollback() }()

	var maxPurgedRev int64
	if err := tx.QueryRowContext(ctx,
		`SELECT COALESCE(MAX(rev), 0) FROM reminders WHERE deleted = 1 AND updated_at < ?`,
		cutoffMs,
	).Scan(&maxPurgedRev); err != nil {
		return 0, fmt.Errorf("query max purged rev: %w", err)
	}
	if maxPurgedRev == 0 {
		return 0, tx.Commit()
	}

	res, err := tx.ExecContext(ctx,
		`DELETE FROM reminders WHERE deleted = 1 AND updated_at < ?`,
		cutoffMs,
	)
	if err != nil {
		return 0, fmt.Errorf("delete tombstones: %w", err)
	}
	purged, err := res.RowsAffected()
	if err != nil {
		return 0, fmt.Errorf("rows affected: %w", err)
	}

	if _, err := tx.ExecContext(ctx,
		`UPDATE meta SET value = MAX(value, ?) WHERE key = 'purge_horizon_rev'`,
		maxPurgedRev,
	); err != nil {
		return 0, fmt.Errorf("update purge_horizon_rev: %w", err)
	}

	if err := tx.Commit(); err != nil {
		return 0, fmt.Errorf("commit purge tx: %w", err)
	}
	return purged, nil
}

// Sync applies incoming changes with last-writer-wins semantics and returns rows newer than since.
func (s *Store) Sync(ctx context.Context, req syncmodel.SyncRequest, now time.Time) (syncmodel.SyncResponse, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return syncmodel.SyncResponse{}, fmt.Errorf("begin sync tx: %w", err)
	}
	defer func() { _ = tx.Rollback() }()

	rev, err := readMeta(ctx, tx, "rev")
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}
	purgeHorizonRev, err := readMeta(ctx, tx, "purge_horizon_rev")
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}

	nowMs := now.UnixMilli()
	maxAllowedMs := now.Add(futureClockLimit).UnixMilli()
	clampTime := func(ts int64) int64 {
		if ts > maxAllowedMs {
			return nowMs
		}
		return ts
	}

	startRev := rev

	for _, r := range req.Reminders {
		r.UpdatedAt = clampTime(r.UpdatedAt)
		var existingUpdatedAt int64
		err := tx.QueryRowContext(ctx, `SELECT updated_at FROM reminders WHERE id = ?`, r.ID).Scan(&existingUpdatedAt)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return syncmodel.SyncResponse{}, fmt.Errorf("select reminder %s: %w", r.ID, err)
		}
		if errors.Is(err, sql.ErrNoRows) || r.UpdatedAt > existingUpdatedAt {
			rev++
			if _, err := tx.ExecContext(ctx, `
				INSERT INTO reminders (id, title, notes, due_date, remind_time, completed_at, deleted, updated_at, rev)
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
				ON CONFLICT(id) DO UPDATE SET
					title = excluded.title,
					notes = excluded.notes,
					due_date = excluded.due_date,
					remind_time = excluded.remind_time,
					completed_at = excluded.completed_at,
					deleted = excluded.deleted,
					updated_at = excluded.updated_at,
					rev = excluded.rev
			`, r.ID, r.Title, r.Notes, r.DueDate, r.RemindTime, r.CompletedAt, boolToInt(r.Deleted), r.UpdatedAt, rev); err != nil {
				return syncmodel.SyncResponse{}, fmt.Errorf("upsert reminder %s: %w", r.ID, err)
			}
		}
	}

	for _, h := range req.Habits {
		h.UpdatedAt = clampTime(h.UpdatedAt)
		var existingUpdatedAt int64
		err := tx.QueryRowContext(ctx, `SELECT updated_at FROM habits WHERE id = ?`, h.ID).Scan(&existingUpdatedAt)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return syncmodel.SyncResponse{}, fmt.Errorf("select habit %s: %w", h.ID, err)
		}
		if errors.Is(err, sql.ErrNoRows) || h.UpdatedAt > existingUpdatedAt {
			rev++
			skipJSON, err := json.Marshal(nonNilStrings(h.SkipWeekdays))
			if err != nil {
				return syncmodel.SyncResponse{}, fmt.Errorf("marshal skip_weekdays: %w", err)
			}
			if _, err := tx.ExecContext(ctx, `
				INSERT INTO habits (id, name, kind, position, skip_weekdays, active, updated_at, rev)
				VALUES (?, ?, ?, ?, ?, ?, ?, ?)
				ON CONFLICT(id) DO UPDATE SET
					name = excluded.name,
					kind = excluded.kind,
					position = excluded.position,
					skip_weekdays = excluded.skip_weekdays,
					active = excluded.active,
					updated_at = excluded.updated_at,
					rev = excluded.rev
			`, h.ID, h.Name, h.Kind, h.Position, string(skipJSON), boolToInt(h.Active), h.UpdatedAt, rev); err != nil {
				return syncmodel.SyncResponse{}, fmt.Errorf("upsert habit %s: %w", h.ID, err)
			}
		}
	}

	for _, e := range req.HabitEntries {
		e.UpdatedAt = clampTime(e.UpdatedAt)
		var existingUpdatedAt int64
		err := tx.QueryRowContext(ctx,
			`SELECT updated_at FROM habit_entries WHERE date = ? AND habit_id = ?`,
			e.Date, e.HabitID,
		).Scan(&existingUpdatedAt)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return syncmodel.SyncResponse{}, fmt.Errorf("select habit_entry %s/%s: %w", e.Date, e.HabitID, err)
		}
		if errors.Is(err, sql.ErrNoRows) || e.UpdatedAt > existingUpdatedAt {
			rev++
			if _, err := tx.ExecContext(ctx, `
				INSERT INTO habit_entries (date, habit_id, value, updated_at, rev)
				VALUES (?, ?, ?, ?, ?)
				ON CONFLICT(date, habit_id) DO UPDATE SET
					value = excluded.value,
					updated_at = excluded.updated_at,
					rev = excluded.rev
			`, e.Date, e.HabitID, e.Value, e.UpdatedAt, rev); err != nil {
				return syncmodel.SyncResponse{}, fmt.Errorf("upsert habit_entry %s/%s: %w", e.Date, e.HabitID, err)
			}
		}
	}

	if rev != startRev {
		if _, err := tx.ExecContext(ctx, `UPDATE meta SET value = ? WHERE key = 'rev'`, rev); err != nil {
			return syncmodel.SyncResponse{}, fmt.Errorf("update meta rev: %w", err)
		}
	}

	fullResync := purgeHorizonRev > 0 && req.Since < purgeHorizonRev

	reminders, err := queryReminders(ctx, tx, req.Since, fullResync)
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}
	habits, err := queryHabits(ctx, tx, req.Since, fullResync)
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}
	entries, err := queryHabitEntries(ctx, tx, req.Since, fullResync)
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}

	if err := tx.Commit(); err != nil {
		return syncmodel.SyncResponse{}, fmt.Errorf("commit sync tx: %w", err)
	}

	return syncmodel.SyncResponse{
		Cursor:       rev,
		FullResync:   fullResync,
		Reminders:    reminders,
		Habits:       habits,
		HabitEntries: entries,
	}, nil
}

func readMeta(ctx context.Context, tx *sql.Tx, key string) (int64, error) {
	var val int64
	if err := tx.QueryRowContext(ctx, `SELECT value FROM meta WHERE key = ?`, key).Scan(&val); err != nil {
		return 0, fmt.Errorf("read meta %q: %w", key, err)
	}
	return val, nil
}

func queryReminders(ctx context.Context, tx *sql.Tx, since int64, fullResync bool) ([]syncmodel.Reminder, error) {
	query := `SELECT id, title, notes, due_date, remind_time, completed_at, deleted, updated_at, rev
		FROM reminders WHERE rev > ? ORDER BY rev ASC`
	var args []any
	if fullResync {
		query = `SELECT id, title, notes, due_date, remind_time, completed_at, deleted, updated_at, rev
			FROM reminders WHERE deleted = 0 ORDER BY rev ASC`
	} else {
		args = append(args, since)
	}

	rows, err := tx.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, fmt.Errorf("query reminders: %w", err)
	}
	defer func() { _ = rows.Close() }()

	out := []syncmodel.Reminder{}
	for rows.Next() {
		var r syncmodel.Reminder
		var dueDate, remindTime sql.NullString
		var completedAt sql.NullInt64
		var deleted int
		if err := rows.Scan(&r.ID, &r.Title, &r.Notes, &dueDate, &remindTime, &completedAt, &deleted, &r.UpdatedAt, &r.Rev); err != nil {
			return nil, fmt.Errorf("scan reminder: %w", err)
		}
		if dueDate.Valid {
			v := dueDate.String
			r.DueDate = &v
		}
		if remindTime.Valid {
			v := remindTime.String
			r.RemindTime = &v
		}
		if completedAt.Valid {
			v := completedAt.Int64
			r.CompletedAt = &v
		}
		r.Deleted = deleted != 0
		out = append(out, r)
	}
	return out, rows.Err()
}

func queryHabits(ctx context.Context, tx *sql.Tx, since int64, fullResync bool) ([]syncmodel.Habit, error) {
	query := `SELECT id, name, kind, position, skip_weekdays, active, updated_at, rev
		FROM habits WHERE rev > ? ORDER BY rev ASC`
	var args []any
	if fullResync {
		query = `SELECT id, name, kind, position, skip_weekdays, active, updated_at, rev
			FROM habits ORDER BY rev ASC`
	} else {
		args = append(args, since)
	}

	rows, err := tx.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, fmt.Errorf("query habits: %w", err)
	}
	defer func() { _ = rows.Close() }()

	out := []syncmodel.Habit{}
	for rows.Next() {
		var h syncmodel.Habit
		var skipJSON string
		var active int
		if err := rows.Scan(&h.ID, &h.Name, &h.Kind, &h.Position, &skipJSON, &active, &h.UpdatedAt, &h.Rev); err != nil {
			return nil, fmt.Errorf("scan habit: %w", err)
		}
		if err := json.Unmarshal([]byte(skipJSON), &h.SkipWeekdays); err != nil {
			return nil, fmt.Errorf("unmarshal skip_weekdays: %w", err)
		}
		h.SkipWeekdays = nonNilStrings(h.SkipWeekdays)
		h.Active = active != 0
		out = append(out, h)
	}
	return out, rows.Err()
}

func queryHabitEntries(ctx context.Context, tx *sql.Tx, since int64, fullResync bool) ([]syncmodel.HabitEntry, error) {
	query := `SELECT date, habit_id, value, updated_at, rev
		FROM habit_entries WHERE rev > ? ORDER BY rev ASC`
	var args []any
	if fullResync {
		query = `SELECT date, habit_id, value, updated_at, rev
			FROM habit_entries ORDER BY rev ASC`
	} else {
		args = append(args, since)
	}

	rows, err := tx.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, fmt.Errorf("query habit_entries: %w", err)
	}
	defer func() { _ = rows.Close() }()

	out := []syncmodel.HabitEntry{}
	for rows.Next() {
		var e syncmodel.HabitEntry
		if err := rows.Scan(&e.Date, &e.HabitID, &e.Value, &e.UpdatedAt, &e.Rev); err != nil {
			return nil, fmt.Errorf("scan habit_entry: %w", err)
		}
		out = append(out, e)
	}
	return out, rows.Err()
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

func nonNilStrings(s []string) []string {
	if s == nil {
		return []string{}
	}
	return s
}

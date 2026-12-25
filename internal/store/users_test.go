package store

import (
	"context"
	"database/sql"
	"fmt"
	"io/fs"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
	"github.com/ksushant881/tasks/migrations"
)

const sharedID = "11111111-1111-4111-8111-111111111111"

// rowsAt returns one row of every kind, with the same ids for every caller.
func rowsAt(text string, updatedAt int64, deleted bool) syncmodel.SyncRequest {
	return syncmodel.SyncRequest{
		Reminders:      []syncmodel.Reminder{{ID: sharedID, Title: text, Deleted: deleted, UpdatedAt: updatedAt}},
		Habits:         []syncmodel.Habit{{ID: "swim", Name: text, Kind: "check", Active: !deleted, UpdatedAt: updatedAt}},
		HabitEntries:   []syncmodel.HabitEntry{{Date: "2026-12-18", HabitID: "swim", Value: text, UpdatedAt: updatedAt}},
		JournalEntries: []syncmodel.JournalEntry{{ID: sharedID, Kind: "journal", Date: "2026-12-18", CreatedAt: 1, Text: text, TranscriptStatus: "none", Deleted: deleted, UpdatedAt: updatedAt}},
	}
}

// texts lists "kind:text" for every row in resp.
func texts(resp syncmodel.SyncResponse) []string {
	out := []string{}
	for _, r := range resp.Reminders {
		out = append(out, "reminder:"+r.Title)
	}
	for _, h := range resp.Habits {
		out = append(out, "habit:"+h.Name)
	}
	for _, e := range resp.HabitEntries {
		out = append(out, "entry:"+e.Value)
	}
	for _, j := range resp.JournalEntries {
		out = append(out, "journal:"+j.Text)
	}
	return out
}

func allKinds(text string) []string {
	return []string{"reminder:" + text, "habit:" + text, "entry:" + text, "journal:" + text}
}

func TestUsersWithTheSameIDsStaySeparate(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	sync := func(user string, since int64, req syncmodel.SyncRequest) syncmodel.SyncResponse {
		t.Helper()
		req.Since = since
		resp, err := st.Sync(ctx, user, req, now)
		if err != nil {
			t.Fatalf("sync %s: %v", user, err)
		}
		return resp
	}
	check := func(step string, resp syncmodel.SyncResponse, want []string) {
		t.Helper()
		if got := texts(resp); !reflect.DeepEqual(got, want) {
			t.Fatalf("%s: got %v, want %v", step, got, want)
		}
	}
	pull := syncmodel.SyncRequest{}

	check("u1 creates", sync("u1", 0, rowsAt("a", 2000, false)), allKinds("a"))
	check("u2 sees nothing", sync("u2", 0, pull), []string{})
	// Older than u1's rows, so a lookup across users would reject it.
	created := sync("u2", 0, rowsAt("b", 1000, false))
	check("u2 creates the same ids", created, allKinds("b"))
	check("u1 keeps its rows", sync("u1", 0, pull), allKinds("a"))
	check("u2 loses a write and gets its own rows back", sync("u2", created.Cursor, rowsAt("old", 500, false)), allKinds("b"))
	check("u1 loses a write and gets its own rows back", sync("u1", created.Cursor, rowsAt("old", 500, false)), allKinds("a"))
	check("u2 updates", sync("u2", created.Cursor, rowsAt("b2", 3000, false)), allKinds("b2"))
	check("u1 is unchanged by the update", sync("u1", 0, pull), allKinds("a"))

	sync("u1", 0, rowsAt("gone", 4000, true))
	check("u2 is unchanged by the delete", sync("u2", 0, pull), allKinds("b2"))
	purged, err := st.PurgeTombstones(ctx, now)
	if err != nil || purged != 1 {
		t.Fatalf("purge: %d rows, %v", purged, err)
	}
	full := sync("u2", 0, pull)
	if !full.FullResync {
		t.Fatal("expected a full resync after the purge")
	}
	check("u2 full resync", full, allKinds("b2"))
	check("u1 full resync", sync("u1", 0, pull), []string{"habit:gone", "entry:gone"})
}

// openV3 creates a database as migrations 001-003 left it, with rows.
func openV3(t *testing.T, path string) *sql.DB {
	t.Helper()
	db, err := sql.Open("sqlite", withPragmas(path))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := db.Exec(q, args...); err != nil {
			t.Fatalf("%s: %v", q, err)
		}
	}
	for _, name := range []string{"001_init.sql", "002_someday.sql", "003_journal.sql"} {
		b, err := fs.ReadFile(migrations.FS, name)
		if err != nil {
			t.Fatal(err)
		}
		exec(string(b))
	}
	exec(`INSERT INTO reminders (id, title, notes, due_date, remind_time, completed_at, deleted, updated_at, rev, someday) VALUES
		('r1', 'Buy milk', 'two', '2026-12-19', '09:30', 5, 0, 100, 1, 0), ('r2', 'Paint', '', NULL, NULL, NULL, 1, 101, 2, 1)`)
	exec(`INSERT INTO habits (id, name, kind, position, skip_weekdays, active, updated_at, rev) VALUES
		('swim', 'Swim', 'check', 3, '["SUN"]', 0, 102, 3)`)
	exec(`INSERT INTO habit_entries (date, habit_id, value, updated_at, rev) VALUES
		('2026-12-18', 'swim', 'x', 103, 4), ('2026-12-19', 'swim', '', 104, 5)`)
	exec(`INSERT INTO journal_entries (id, kind, date, created_at, text, audio_id, audio_seconds, transcript_status, deleted, updated_at, rev) VALUES
		('j1', 'good_thing', '2026-12-18', 7, 'Sun', 'a1', 12, 'pending', 0, 105, 6), ('j2', 'journal', '2026-12-18', 8, 'Rain', NULL, NULL, 'done', 1, 106, 7)`)
	exec(`UPDATE meta SET value = 7 WHERE key = 'rev'`)
	exec(`PRAGMA user_version = 3`)
	return db
}

var v3Columns = map[string]string{
	"reminders":       "id, title, notes, due_date, remind_time, completed_at, deleted, updated_at, rev, someday",
	"habits":          "id, name, kind, position, skip_weekdays, active, updated_at, rev",
	"habit_entries":   "date, habit_id, value, updated_at, rev",
	"journal_entries": "id, kind, date, created_at, text, audio_id, audio_seconds, transcript_status, deleted, updated_at, rev",
	"meta":            "key, value",
}

func dump(t *testing.T, db *sql.DB) map[string][]string {
	t.Helper()
	out := map[string][]string{}
	for table, cols := range v3Columns {
		rows, err := db.Query("SELECT " + cols + " FROM " + table + " ORDER BY 1, 2")
		if err != nil {
			t.Fatalf("dump %s: %v", table, err)
		}
		n := strings.Count(cols, ",") + 1
		for rows.Next() {
			vals := make([]any, n)
			ptrs := make([]any, n)
			for i := range vals {
				ptrs[i] = &vals[i]
			}
			if err := rows.Scan(ptrs...); err != nil {
				t.Fatal(err)
			}
			out[table] = append(out[table], fmt.Sprintf("%#v", vals))
		}
		_ = rows.Close()
	}
	return out
}

func TestMigrationGivesOldRowsToFirstUser(t *testing.T) {
	path := filepath.Join(t.TempDir(), "old.db")
	old := openV3(t, path)
	before := dump(t, old)
	_ = old.Close()

	st, err := Open(path)
	if err != nil {
		t.Fatalf("open old database: %v", err)
	}
	defer func() { _ = st.Close() }()
	if after := dump(t, st.db); !reflect.DeepEqual(before, after) {
		t.Fatalf("rows changed:\nbefore %v\nafter  %v", before, after)
	}
	for table := range v3Columns {
		if table == "meta" {
			continue
		}
		var others int
		if err := st.db.QueryRow("SELECT COUNT(*) FROM " + table + " WHERE user_id <> 'u1'").Scan(&others); err != nil || others != 0 {
			t.Fatalf("%s: %d rows not of u1, %v", table, others, err)
		}
	}

	resp, err := st.Sync(context.Background(), "u1", syncmodel.SyncRequest{Since: 7}, time.UnixMilli(200))
	if err != nil {
		t.Fatal(err)
	}
	if resp.FullResync || resp.Cursor != 7 || len(texts(resp)) != 0 {
		t.Fatalf("an old cursor must continue without new rows, got %+v", resp)
	}
}

func TestFailedMigrationLeavesTheOldDatabase(t *testing.T) {
	path := filepath.Join(t.TempDir(), "old.db")
	old := openV3(t, path)
	before := dump(t, old)
	// Makes migration 004 fail after it has already replaced the reminders table.
	if _, err := old.Exec(`CREATE TABLE habits_new (x)`); err != nil {
		t.Fatal(err)
	}
	if st, err := Open(path); err == nil {
		_ = st.Close()
		t.Fatal("expected the migration to fail")
	}
	if after := dump(t, old); !reflect.DeepEqual(before, after) {
		t.Fatalf("rows changed:\nbefore %v\nafter  %v", before, after)
	}
	var version, userColumns int
	if err := old.QueryRow("PRAGMA user_version").Scan(&version); err != nil {
		t.Fatal(err)
	}
	if err := old.QueryRow(`SELECT COUNT(*) FROM pragma_table_info('reminders') WHERE name = 'user_id'`).Scan(&userColumns); err != nil {
		t.Fatal(err)
	}
	if version != 3 || userColumns != 0 {
		t.Fatalf("expected the version 3 schema, got version %d, user_id columns %d", version, userColumns)
	}
}

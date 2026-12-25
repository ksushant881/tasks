package store

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

func openTestStore(t *testing.T) *Store {
	t.Helper()
	dbPath := filepath.Join(t.TempDir(), "test.db")
	st, err := Open(dbPath)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st
}

func strPtr(s string) *string { return &s }
func int64Ptr(i int64) *int64 { return &i }

func TestMigrationsIdempotent(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "migrate.db")
	st1, err := Open(dbPath)
	if err != nil {
		t.Fatalf("first Open failed: %v", err)
	}
	if err := st1.Ping(context.Background()); err != nil {
		t.Fatalf("Ping failed: %v", err)
	}
	_ = st1.Close()

	// Re-open existing DB to verify migrations are idempotent.
	st2, err := Open(dbPath)
	if err != nil {
		t.Fatalf("second Open failed: %v", err)
	}
	defer func() { _ = st2.Close() }()

	var version int
	if err := st2.db.QueryRow("PRAGMA user_version;").Scan(&version); err != nil {
		t.Fatalf("read user_version: %v", err)
	}
	if version != 4 {
		t.Fatalf("expected user_version 4, got %d", version)
	}
}

func TestReminderRoundTrip(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	id := "11111111-1111-4111-8111-111111111111"

	// Create
	resp, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  0,
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID:        id,
			Title:     "Buy milk",
			DueDate:   strPtr("2026-12-19"),
			UpdatedAt: now.UnixMilli(),
		}},
	}, now)
	if err != nil {
		t.Fatalf("create sync: %v", err)
	}
	if resp.Cursor != 1 || len(resp.Reminders) != 1 || resp.Reminders[0].Title != "Buy milk" {
		t.Fatalf("unexpected create response: %+v", resp)
	}

	// Update + complete
	doneAt := now.Add(time.Minute).UnixMilli()
	resp, err = st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  resp.Cursor,
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID:          id,
			Title:       "Buy oat milk",
			DueDate:     strPtr("2026-12-19"),
			CompletedAt: int64Ptr(doneAt),
			UpdatedAt:   doneAt,
		}},
	}, now.Add(time.Minute))
	if err != nil {
		t.Fatalf("update sync: %v", err)
	}
	if resp.Cursor != 2 || len(resp.Reminders) != 1 || resp.Reminders[0].CompletedAt == nil || resp.Reminders[0].Title != "Buy oat milk" {
		t.Fatalf("unexpected update response: %+v", resp)
	}

	// Delete (tombstone)
	delAt := now.Add(2 * time.Minute).UnixMilli()
	resp, err = st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  resp.Cursor,
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID:        id,
			Title:     "Buy oat milk",
			Deleted:   true,
			UpdatedAt: delAt,
		}},
	}, now.Add(2*time.Minute))
	if err != nil {
		t.Fatalf("delete sync: %v", err)
	}
	if resp.Cursor != 3 || len(resp.Reminders) != 1 || !resp.Reminders[0].Deleted {
		t.Fatalf("unexpected delete response: %+v", resp)
	}
}

func TestLastWriterWins(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	id := "22222222-2222-4222-8222-222222222222"
	t100 := now.UnixMilli()
	t200 := now.Add(10 * time.Second).UnixMilli()
	t050 := now.Add(-10 * time.Second).UnixMilli()

	// Initial write at t100
	if _, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: id, Title: "v1", UpdatedAt: t100,
		}},
	}, now); err != nil {
		t.Fatalf("v1 sync: %v", err)
	}

	// Tie (t100) keeps stored row
	resp, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  0,
		Device: "vault",
		Reminders: []syncmodel.Reminder{{
			ID: id, Title: "v1-tie", UpdatedAt: t100,
		}},
	}, now)
	if err != nil {
		t.Fatalf("tie sync: %v", err)
	}
	if resp.Cursor != 1 || resp.Reminders[0].Title != "v1" {
		t.Fatalf("tie should keep stored row, got %+v", resp.Reminders[0])
	}

	// Older (t050) loses
	resp, err = st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  0,
		Device: "vault",
		Reminders: []syncmodel.Reminder{{
			ID: id, Title: "v0-older", UpdatedAt: t050,
		}},
	}, now)
	if err != nil {
		t.Fatalf("older sync: %v", err)
	}
	if resp.Cursor != 1 || resp.Reminders[0].Title != "v1" {
		t.Fatalf("older write should lose, got %+v", resp.Reminders[0])
	}

	// Newer (t200) wins
	resp, err = st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  1,
		Device: "vault",
		Reminders: []syncmodel.Reminder{{
			ID: id, Title: "v2-newer", UpdatedAt: t200,
		}},
	}, now)
	if err != nil {
		t.Fatalf("newer sync: %v", err)
	}
	if resp.Cursor != 2 || len(resp.Reminders) != 1 || resp.Reminders[0].Title != "v2-newer" {
		t.Fatalf("newer write should win, got %+v", resp)
	}
}

func TestClockClamp(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	farFuture := now.Add(48 * time.Hour).UnixMilli()
	id := "33333333-3333-4333-8333-333333333333"

	resp, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: id, Title: "Future item", UpdatedAt: farFuture,
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync: %v", err)
	}
	if resp.Reminders[0].UpdatedAt != now.UnixMilli() {
		t.Fatalf("expected clamped updated_at %d, got %d", now.UnixMilli(), resp.Reminders[0].UpdatedAt)
	}
}

func TestCursorPagination(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)

	id1 := "44444444-4444-4444-8444-444444444444"
	id2 := "55555555-5555-4555-8555-555555555555"

	r1, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: id1, Title: "First", UpdatedAt: now.UnixMilli(),
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync 1: %v", err)
	}

	r2, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r1.Cursor,
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: id2, Title: "Second", UpdatedAt: now.Add(time.Second).UnixMilli(),
		}},
	}, now.Add(time.Second))
	if err != nil {
		t.Fatalf("sync 2: %v", err)
	}
	if len(r2.Reminders) != 1 || r2.Reminders[0].ID != id2 {
		t.Fatalf("expected only second reminder, got %+v", r2.Reminders)
	}
}

func TestTombstonePurgeAndFullResync(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	base := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)

	deletedID := "66666666-6666-4666-8666-666666666666"
	liveID := "77777777-7777-4777-8777-777777777777"

	// Create old deleted reminder at base
	r1, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: deletedID, Title: "Old deleted", Deleted: true, UpdatedAt: base.UnixMilli(),
		}},
	}, base)
	if err != nil {
		t.Fatalf("sync deleted: %v", err)
	}

	// Create live reminder 100 days later
	later := base.Add(100 * 24 * time.Hour)
	r2, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r1.Cursor,
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: liveID, Title: "Still live", UpdatedAt: later.UnixMilli(),
		}},
	}, later)
	if err != nil {
		t.Fatalf("sync live: %v", err)
	}

	purged, err := st.PurgeTombstones(ctx, later)
	if err != nil {
		t.Fatalf("PurgeTombstones: %v", err)
	}
	if purged != 1 {
		t.Fatalf("expected 1 purged tombstone, got %d", purged)
	}

	// Client with since=0 (before purge horizon rev=1) gets full_resync=true and only live rows.
	res, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  0,
		Device: "phone",
	}, later)
	if err != nil {
		t.Fatalf("resync: %v", err)
	}
	if !res.FullResync {
		t.Fatalf("expected full_resync=true")
	}
	if len(res.Reminders) != 1 || res.Reminders[0].ID != liveID {
		t.Fatalf("expected only live reminder after purge, got %+v", res.Reminders)
	}

	// Client already past purge horizon (since=r2.Cursor) does not get full_resync.
	res2, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r2.Cursor,
		Device: "phone",
	}, later)
	if err != nil {
		t.Fatalf("incremental sync: %v", err)
	}
	if res2.FullResync || len(res2.Reminders) != 0 {
		t.Fatalf("expected incremental empty sync, got %+v", res2)
	}
}

func TestLosingWriteReturned(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	remID := "88888888-8888-4888-8888-888888888888"

	// Initial write at updated_at=2000
	r1, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: remID, Title: "Server wins", UpdatedAt: 2000,
		}},
		Habits: []syncmodel.Habit{{
			ID: "gym", Name: "Gym", Kind: "check", Position: 0, Active: true, UpdatedAt: 2000,
		}},
		HabitEntries: []syncmodel.HabitEntry{{
			Date: "2026-12-18", HabitID: "gym", Value: "x", UpdatedAt: 2000,
		}},
	}, now)
	if err != nil {
		t.Fatalf("initial sync: %v", err)
	}

	// Losing write (older updated_at=1000) with since=r1.Cursor must return stored rows.
	r2, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r1.Cursor,
		Device: "vault",
		Reminders: []syncmodel.Reminder{
			{ID: remID, Title: "Stale client", UpdatedAt: 1000},
			{ID: remID, Title: "Tie client", UpdatedAt: 2000},
		},
		Habits: []syncmodel.Habit{{
			ID: "gym", Name: "Old Gym", Kind: "check", Position: 0, Active: true, UpdatedAt: 1000,
		}},
		HabitEntries: []syncmodel.HabitEntry{{
			Date: "2026-12-18", HabitID: "gym", Value: "-", UpdatedAt: 1000,
		}},
	}, now)
	if err != nil {
		t.Fatalf("losing sync: %v", err)
	}
	if r2.Cursor != r1.Cursor {
		t.Fatalf("expected cursor %d unchanged, got %d", r1.Cursor, r2.Cursor)
	}
	if len(r2.Reminders) != 1 || r2.Reminders[0].Title != "Server wins" {
		t.Fatalf("expected 1 stored reminder, got %+v", r2.Reminders)
	}
	if len(r2.Habits) != 1 || r2.Habits[0].Name != "Gym" {
		t.Fatalf("expected 1 stored habit, got %+v", r2.Habits)
	}
	if len(r2.HabitEntries) != 1 || r2.HabitEntries[0].Value != "x" {
		t.Fatalf("expected 1 stored habit_entry, got %+v", r2.HabitEntries)
	}
}

func TestPragmasInDSN(t *testing.T) {
	st := openTestStore(t)

	var busyTimeout, foreignKeys, cacheSize int
	var journalMode string
	if err := st.db.QueryRow("PRAGMA busy_timeout;").Scan(&busyTimeout); err != nil {
		t.Fatalf("busy_timeout: %v", err)
	}
	if err := st.db.QueryRow("PRAGMA foreign_keys;").Scan(&foreignKeys); err != nil {
		t.Fatalf("foreign_keys: %v", err)
	}
	if err := st.db.QueryRow("PRAGMA journal_mode;").Scan(&journalMode); err != nil {
		t.Fatalf("journal_mode: %v", err)
	}
	if err := st.db.QueryRow("PRAGMA cache_size;").Scan(&cacheSize); err != nil {
		t.Fatalf("cache_size: %v", err)
	}
	if busyTimeout != 5000 || foreignKeys != 1 || journalMode != "wal" || cacheSize != -2000 {
		t.Fatalf("unexpected pragmas: busy=%d fk=%d journal=%q cache=%d", busyTimeout, foreignKeys, journalMode, cacheSize)
	}
}

func TestReminderSomedayRoundTripAndLWW(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 22, 12, 0, 0, 0, time.UTC)
	remID := "99999999-9999-4999-8999-999999999999"

	r1, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: remID, Title: "Learn piano", Someday: true, UpdatedAt: 1000,
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync 1: %v", err)
	}
	if len(r1.Reminders) != 1 || !r1.Reminders[0].Someday {
		t.Fatalf("expected someday=true, got %+v", r1.Reminders)
	}

	// Older update trying to clear someday loses.
	r2, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r1.Cursor,
		Device: "vault",
		Reminders: []syncmodel.Reminder{{
			ID: remID, Title: "Learn piano", Someday: false, UpdatedAt: 500,
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync 2: %v", err)
	}
	if len(r2.Reminders) != 1 || !r2.Reminders[0].Someday {
		t.Fatalf("expected someday=true preserved on LWW loss, got %+v", r2.Reminders)
	}

	// Newer update clears someday.
	r3, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r2.Cursor,
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: remID, Title: "Learn piano", Someday: false, UpdatedAt: 2000,
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync 3: %v", err)
	}
	if len(r3.Reminders) != 1 || r3.Reminders[0].Someday {
		t.Fatalf("expected someday=false after newer update, got %+v", r3.Reminders)
	}
}

func TestJournalEntryRoundTripAndLWW(t *testing.T) {
	st := openTestStore(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 22, 12, 0, 0, 0, time.UTC)
	jID := "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
	aID := "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
	secs := 12

	r1, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Device: "phone",
		JournalEntries: []syncmodel.JournalEntry{{
			ID:               jID,
			Kind:             "good_thing",
			Date:             "2026-12-22",
			CreatedAt:        1000,
			AudioID:          &aID,
			AudioSeconds:     &secs,
			TranscriptStatus: "pending",
			UpdatedAt:        1000,
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync 1: %v", err)
	}
	if len(r1.JournalEntries) != 1 || r1.JournalEntries[0].TranscriptStatus != "pending" {
		t.Fatalf("expected 1 pending journal entry, got %+v", r1.JournalEntries)
	}

	// Vault writes transcript back with newer updated_at.
	r2, err := st.Sync(ctx, "u1", syncmodel.SyncRequest{
		Since:  r1.Cursor,
		Device: "vault",
		JournalEntries: []syncmodel.JournalEntry{{
			ID:               jID,
			Kind:             "good_thing",
			Date:             "2026-12-22",
			CreatedAt:        1000,
			Text:             "Had a great walk",
			AudioID:          &aID,
			AudioSeconds:     &secs,
			TranscriptStatus: "done",
			UpdatedAt:        2000,
		}},
	}, now)
	if err != nil {
		t.Fatalf("sync 2: %v", err)
	}
	if len(r2.JournalEntries) != 1 || r2.JournalEntries[0].Text != "Had a great walk" || r2.JournalEntries[0].TranscriptStatus != "done" {
		t.Fatalf("expected transcript done, got %+v", r2.JournalEntries)
	}
}

package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

func TestDryRunNoServerWritesAndUnchangedFiles(t *testing.T) {
	tmp := t.TempDir()
	cfgDir := filepath.Join(tmp, "cfg")
	vaultDir := filepath.Join(tmp, "vault")
	if err := os.MkdirAll(cfgDir, 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(vaultDir, "Health"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(vaultDir, "Planning"), 0o755); err != nil {
		t.Fatal(err)
	}

	cfgBytes, _ := json.Marshal(Config{
		ServerURL: "http://fake.local",
		VaultPath: vaultDir,
	})
	if err := os.WriteFile(filepath.Join(cfgDir, "config.json"), cfgBytes, 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(cfgDir, "token"), []byte("tok\n"), 0o600); err != nil {
		t.Fatal(err)
	}

	stateBytes, _ := json.Marshal(State{
		Cursor: 5,
		LastMerged: map[string]map[string]string{
			"2026-12-21": {"gym": "", "home-food-only": ""},
		},
	})
	statePath := filepath.Join(cfgDir, "state.json")
	if err := os.WriteFile(statePath, stateBytes, 0o600); err != nil {
		t.Fatal(err)
	}

	habitsOrig := "# Daily Habits\n\n## Log\n\n| Date | Gym | Home food only | Notes |\n| :--- | :---: | :---: | :--- |\n| 2026-12-19 | x | x | ok |\n| 2026-12-20 | x |  |  |\n| 2026-12-21 | x |  | local note |\n"
	habitsPath := filepath.Join(vaultDir, "Health", "Daily Habits.md")
	if err := os.WriteFile(habitsPath, []byte(habitsOrig), 0o644); err != nil {
		t.Fatal(err)
	}
	remOrig := "# Reminders\n\n## Today\n\n_None_\n"
	remPath := filepath.Join(vaultDir, "Planning", "Reminders.md")
	if err := os.WriteFile(remPath, []byte(remOrig), 0o644); err != nil {
		t.Fatal(err)
	}

	habitsStatBefore, _ := os.Stat(habitsPath)
	remStatBefore, _ := os.Stat(remPath)
	stateStatBefore, _ := os.Stat(statePath)

	serverWrites := 0
	var calls int
	fakePost := func(_, _ string, payload syncmodel.SyncRequest) (syncmodel.SyncResponse, error) {
		calls++
		serverWrites += len(payload.Habits) + len(payload.HabitEntries) + len(payload.Reminders)
		return syncmodel.SyncResponse{
			Cursor: 6,
			HabitEntries: []syncmodel.HabitEntry{
				{Date: "2026-12-21", HabitID: "gym", Value: "-", UpdatedAt: 1000},
				{Date: "2026-12-21", HabitID: "home-food-only", Value: "x", UpdatedAt: 1000},
			},
			Reminders: []syncmodel.Reminder{
				{ID: "r1", Title: "Buy milk", UpdatedAt: 1000},
			},
		}, nil
	}

	var out, errOut bytes.Buffer
	now := time.Date(2026, 12, 22, 12, 0, 0, 0, time.UTC)
	if err := syncWith(cfgDir, true, now, fakePost, &out, &errOut); err != nil {
		t.Fatalf("syncWith dry-run: %v", err)
	}

	if calls != 1 {
		t.Fatalf("expected exactly 1 read-only sync call, got %d", calls)
	}
	if serverWrites != 0 {
		t.Fatalf("expected 0 server writes during dry-run, got %d", serverWrites)
	}

	// Verify files and state are byte-for-byte and mtime-unchanged.
	habitsAfter, _ := os.ReadFile(habitsPath)
	remAfter, _ := os.ReadFile(remPath)
	stateAfter, _ := os.ReadFile(statePath)
	if string(habitsAfter) != habitsOrig || string(remAfter) != remOrig || string(stateAfter) != string(stateBytes) {
		t.Fatal("dry-run modified files or state on disk")
	}
	habitsStatAfter, _ := os.Stat(habitsPath)
	remStatAfter, _ := os.Stat(remPath)
	stateStatAfter, _ := os.Stat(statePath)
	if !habitsStatAfter.ModTime().Equal(habitsStatBefore.ModTime()) ||
		!remStatAfter.ModTime().Equal(remStatBefore.ModTime()) ||
		!stateStatAfter.ModTime().Equal(stateStatBefore.ModTime()) {
		t.Fatal("dry-run changed file mtime")
	}

	got := out.String()
	wantGoldenBytes, err := os.ReadFile(filepath.Join("testdata", "dryrun_golden.txt"))
	if err != nil {
		t.Fatalf("read dryrun golden: %v", err)
	}
	want := strings.ReplaceAll(string(wantGoldenBytes), "\r\n", "\n")
	if got != want {
		t.Fatalf("dry-run output mismatch:\ngot:\n%s\nwant:\n%s", got, want)
	}
}

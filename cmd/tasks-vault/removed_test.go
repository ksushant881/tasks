package main

import (
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

func TestRemovedColumnIsSentInactiveUntilItArrives(t *testing.T) {
	cfgDir, vaultDir := t.TempDir(), t.TempDir()
	write := func(path, content string) {
		t.Helper()
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	write(filepath.Join(cfgDir, "config.json"), `{"server_url":"http://fake.local","vault_path":"`+filepath.ToSlash(vaultDir)+`"}`)
	write(filepath.Join(cfgDir, "token"), "tok")
	setColumns := func(cols string) {
		header := "| Date | " + cols + "Notes |"
		sep := strings.Repeat("| --- ", strings.Count(header, "|")-1) + "|"
		write(filepath.Join(vaultDir, "Health", "Daily Habits.md"), "## Log\n\n"+header+"\n"+sep+"\n")
	}

	offline := false
	deps := journalDeps{}
	run := func() string {
		t.Helper()
		var sent []string
		post := func(_, _ string, p syncmodel.SyncRequest) (syncmodel.SyncResponse, error) {
			for _, h := range p.Habits {
				s := h.ID
				if !h.Active {
					s += " off"
				}
				sent = append(sent, s)
			}
			if offline {
				return syncmodel.SyncResponse{}, errors.New("offline")
			}
			return syncmodel.SyncResponse{Cursor: 1}, nil
		}
		if err := syncWithDeps(cfgDir, false, time.Date(2026, 12, 25, 12, 0, 0, 0, time.UTC), post, deps, io.Discard, io.Discard); err != nil {
			t.Fatal(err)
		}
		return strings.Join(sent, ", ")
	}
	expect := func(step, want string) {
		t.Helper()
		if got := run(); got != want {
			t.Fatalf("%s: sent %q, want %q", step, got, want)
		}
	}

	setColumns("Swim | Wake 7 | ")
	expect("first run", "swim, wake-7")
	setColumns("Swim | Wake up | ")
	offline = true
	expect("renamed, offline", "swim, wake-up, wake-7 off")
	offline = false
	expect("renamed, retried", "swim, wake-up, wake-7 off")
	expect("already removed", "swim, wake-up")
	setColumns("")
	expect("no habit columns", "")
	deps.claudeUsage = func() (string, error) {
		return "Current session: 1% used\nCurrent week (all models): 2% used\n", nil
	}
	expect("claude limits", "claude-usage off")
	deps.claudeUsage = func() (string, error) { return "", errors.New("not logged in") }
	expect("claude fails", "")
}

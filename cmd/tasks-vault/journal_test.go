package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
	"github.com/ksushant881/tasks/internal/vault"
)

func TestJournalSyncPipelineAudioTranscribePushDelete(t *testing.T) {
	vaultDir := t.TempDir()
	cfgDir := t.TempDir()
	if err := os.WriteFile(filepath.Join(vaultDir, ".gitignore"), []byte("Journal/audio/\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(vaultDir, "Health"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(vaultDir, "Health", "Daily Habits.md"), []byte("## Log\n\n| Date | Gym |\n| --- | --- |\n"), 0o644); err != nil {
		t.Fatal(err)
	}

	audioID := "11111111-2222-4333-8444-555555555555"
	var gotDeleted bool
	var gotPushedText string
	var gotPushedStatus string

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch {
		case r.Method == http.MethodPost && r.URL.Path == "/api/v1/sync":
			var req syncmodel.SyncRequest
			_ = json.NewDecoder(r.Body).Decode(&req)
			if len(req.JournalEntries) > 0 {
				gotPushedText = req.JournalEntries[0].Text
				gotPushedStatus = req.JournalEntries[0].TranscriptStatus
				_ = json.NewEncoder(w).Encode(syncmodel.SyncResponse{
					Cursor:         2,
					JournalEntries: req.JournalEntries,
				})
				return
			}
			_ = json.NewEncoder(w).Encode(syncmodel.SyncResponse{
				Cursor: 1,
				JournalEntries: []syncmodel.JournalEntry{{
					ID:               "j1",
					Kind:             "journal",
					Date:             "2026-12-22",
					CreatedAt:        1766394000000,
					AudioID:          &audioID,
					TranscriptStatus: "pending",
					UpdatedAt:        1000,
				}},
			})
		case r.Method == http.MethodGet && r.URL.Path == "/api/v1/audio/"+audioID:
			_, _ = w.Write([]byte("fake-m4a-bytes"))
		case r.Method == http.MethodDelete && r.URL.Path == "/api/v1/audio/"+audioID:
			gotDeleted = true
			w.WriteHeader(http.StatusNoContent)
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer srv.Close()

	cfgBytes, _ := json.Marshal(Config{ServerURL: srv.URL, VaultPath: vaultDir})
	_ = os.WriteFile(filepath.Join(cfgDir, "config.json"), cfgBytes, 0o644)
	_ = os.WriteFile(filepath.Join(cfgDir, "token"), []byte("tok"), 0o600)

	deps := journalDeps{
		downloadAudio: downloadAudioHTTP,
		deleteAudio:   deleteAudioHTTP,
		transcribe: func(path string) (string, error) {
			return "Transcribed morning thought.", nil
		},
	}

	var out, errOut bytes.Buffer
	now := time.Date(2026, 12, 22, 10, 0, 0, 0, time.UTC)
	if err := syncWithDeps(cfgDir, false, now, postSync, deps, &out, &errOut); err != nil {
		t.Fatalf("syncWithDeps: %v (errOut=%s)", err, errOut.String())
	}

	if gotPushedStatus != "done" || gotPushedText != "Transcribed morning thought." {
		t.Fatalf("expected pushed done transcript, got status=%q text=%q", gotPushedStatus, gotPushedText)
	}
	if !gotDeleted {
		t.Fatal("expected DELETE /api/v1/audio/{id} after transcript push")
	}

	dailyPath := filepath.Join(vaultDir, "Journal", "2026", "2026-12-22.md")
	b, err := os.ReadFile(dailyPath)
	if err != nil {
		t.Fatalf("read daily journal: %v", err)
	}
	if !strings.Contains(string(b), "Transcribed morning thought.") {
		t.Fatalf("daily journal missing transcript: %s", string(b))
	}
}

func TestJournalSkipsAudioWithoutGitignoreAndRetriesFailures(t *testing.T) {
	vaultDir := t.TempDir()
	cfgDir := t.TempDir()
	if err := os.MkdirAll(filepath.Join(vaultDir, "Health"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(vaultDir, "Health", "Daily Habits.md"), []byte("## Log\n\n| Date | Gym |\n| --- | --- |\n"), 0o644); err != nil {
		t.Fatal(err)
	}

	audioID := "22222222-2222-4333-8444-555555555555"
	var downloadCalls int
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var req syncmodel.SyncRequest
		_ = json.NewDecoder(r.Body).Decode(&req)
		if len(req.JournalEntries) > 0 {
			_ = json.NewEncoder(w).Encode(syncmodel.SyncResponse{Cursor: 2, JournalEntries: req.JournalEntries})
			return
		}
		_ = json.NewEncoder(w).Encode(syncmodel.SyncResponse{
			Cursor: 1,
			JournalEntries: []syncmodel.JournalEntry{{
				ID:               "j-fail",
				Kind:             "journal",
				Date:             "2026-12-22",
				CreatedAt:        1766394000000,
				AudioID:          &audioID,
				TranscriptStatus: "pending",
				UpdatedAt:        1000,
			}},
		})
	}))
	defer srv.Close()

	cfgBytes, _ := json.Marshal(Config{ServerURL: srv.URL, VaultPath: vaultDir})
	_ = os.WriteFile(filepath.Join(cfgDir, "config.json"), cfgBytes, 0o644)
	_ = os.WriteFile(filepath.Join(cfgDir, "token"), []byte("tok"), 0o600)

	deps := journalDeps{
		downloadAudio: func(baseURL, token, id, dest string) error {
			downloadCalls++
			return os.WriteFile(dest, []byte("x"), 0o644)
		},
		deleteAudio: deleteAudioHTTP,
		transcribe:  func(path string) (string, error) { return "", errors.New("vibe failed") },
	}

	var out, errOut bytes.Buffer
	now := time.Date(2026, 12, 22, 10, 0, 0, 0, time.UTC)
	if err := syncWithDeps(cfgDir, false, now, postSync, deps, &out, &errOut); err != nil {
		t.Fatal(err)
	}
	if downloadCalls != 0 {
		t.Fatalf("expected 0 audio downloads when .gitignore missing, got %d", downloadCalls)
	}
	if !strings.Contains(errOut.String(), "Journal/audio/") {
		t.Fatalf("expected .gitignore warning in errOut, got %q", errOut.String())
	}

	// Add .gitignore and verify 3 retries -> failed status.
	_ = os.WriteFile(filepath.Join(vaultDir, ".gitignore"), []byte("Journal/audio/\n"), 0o644)
	for i := 0; i < 3; i++ {
		errOut.Reset()
		if err := syncWithDeps(cfgDir, false, now.Add(time.Duration(i+1)*time.Minute), postSync, deps, &out, &errOut); err != nil {
			t.Fatal(err)
		}
	}
	st := loadState(cfgDir)
	if len(st.JournalEntries) == 0 || st.JournalEntries[0].TranscriptStatus != "failed" {
		t.Fatalf("expected transcript_status=failed after 3 retries, got %+v", st.JournalEntries)
	}
	_ = vault.JournalBlockStart
}

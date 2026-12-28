package main

import (
	"bytes"
	"crypto/rand"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
	"github.com/ksushant881/tasks/internal/vault"
)

type Config struct {
	ServerURL         string              `json:"server_url"`
	VaultPath         string              `json:"vault_path"`
	HabitSkipWeekdays map[string][]string `json:"habit_skip_weekdays"`
}

type State struct {
	Cursor         int64                        `json:"cursor"`
	LastSyncAt     string                       `json:"last_sync_at"`
	LastError      string                       `json:"last_error,omitempty"`
	LastMerged     map[string]map[string]string `json:"last_merged"`
	Reminders      []syncmodel.Reminder         `json:"reminders"`
	Entries        []syncmodel.HabitEntry       `json:"entries"`
	JournalEntries []syncmodel.JournalEntry     `json:"journal_entries,omitempty"`
	JournalRetries map[string]int               `json:"journal_retries,omitempty"`
	Habits         []syncmodel.Habit            `json:"habits,omitempty"`
}

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "usage: tasks-vault <sync|add|status> [flags]")
		os.Exit(2)
	}

	sub := os.Args[1]
	switch sub {
	case "sync":
		fs := flag.NewFlagSet("sync", flag.ExitOnError)
		dryRun := fs.Bool("dry-run", false, "print planned changes without writing")
		cfgDir := fs.String("config-dir", defaultConfigDir(), "config directory")
		_ = fs.Parse(os.Args[2:])
		if err := runSync(*cfgDir, *dryRun); err != nil {
			fmt.Fprintf(os.Stderr, "tasks-vault sync: %v\n", err)
			os.Exit(1)
		}
	case "add":
		fs := flag.NewFlagSet("add", flag.ExitOnError)
		due := fs.String("due", "", "due date YYYY-MM-DD")
		at := fs.String("at", "", "remind time HH:MM")
		cfgDir := fs.String("config-dir", defaultConfigDir(), "config directory")
		_ = fs.Parse(os.Args[2:])
		if fs.NArg() < 1 {
			fmt.Fprintln(os.Stderr, "usage: tasks-vault add \"<title>\" [--due YYYY-MM-DD] [--at HH:MM]")
			os.Exit(2)
		}
		if err := runAdd(*cfgDir, fs.Arg(0), *due, *at); err != nil {
			fmt.Fprintf(os.Stderr, "tasks-vault add: %v\n", err)
			os.Exit(1)
		}
	case "status":
		fs := flag.NewFlagSet("status", flag.ExitOnError)
		cfgDir := fs.String("config-dir", defaultConfigDir(), "config directory")
		_ = fs.Parse(os.Args[2:])
		if err := runStatus(*cfgDir); err != nil {
			fmt.Fprintf(os.Stderr, "tasks-vault status: %v\n", err)
			os.Exit(1)
		}
	default:
		fmt.Fprintf(os.Stderr, "unknown subcommand %q\n", sub)
		os.Exit(2)
	}
}

func defaultConfigDir() string {
	appData := os.Getenv("APPDATA")
	if appData == "" {
		home, _ := os.UserHomeDir()
		appData = filepath.Join(home, ".config")
	}
	return filepath.Join(appData, "tasks-vault")
}

func loadConfigAndToken(dir string) (Config, string, error) {
	cfgBytes, err := os.ReadFile(filepath.Join(dir, "config.json"))
	if err != nil {
		return Config{}, "", fmt.Errorf("read config.json: %w", err)
	}
	var cfg Config
	if err := json.Unmarshal(cfgBytes, &cfg); err != nil {
		return Config{}, "", fmt.Errorf("parse config.json: %w", err)
	}
	tokBytes, err := os.ReadFile(filepath.Join(dir, "token"))
	if err != nil {
		return Config{}, "", fmt.Errorf("read token: %w", err)
	}
	return cfg, strings.TrimSpace(string(tokBytes)), nil
}

func loadState(dir string) State {
	b, err := os.ReadFile(filepath.Join(dir, "state.json"))
	if err != nil {
		return State{LastMerged: map[string]map[string]string{}}
	}
	var s State
	if err := json.Unmarshal(b, &s); err != nil {
		return State{LastMerged: map[string]map[string]string{}}
	}
	if s.LastMerged == nil {
		s.LastMerged = map[string]map[string]string{}
	}
	if s.JournalRetries == nil {
		s.JournalRetries = map[string]int{}
	}
	return s
}

func saveState(dir string, s State) error {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	b, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(dir, "state.json"), b, 0o600)
}

type postSyncFunc func(baseURL, token string, payload syncmodel.SyncRequest) (syncmodel.SyncResponse, error)

func runSync(cfgDir string, dryRun bool) error {
	return syncWith(cfgDir, dryRun, time.Now(), postSync, os.Stdout, os.Stderr)
}

func syncWith(cfgDir string, dryRun bool, now time.Time, post postSyncFunc, out, errOut io.Writer) error {
	return syncWithDeps(cfgDir, dryRun, now, post, defaultJournalDeps(), out, errOut)
}

func syncWithDeps(cfgDir string, dryRun bool, now time.Time, post postSyncFunc, deps journalDeps, out, errOut io.Writer) error {
	cfg, token, err := loadConfigAndToken(cfgDir)
	if err != nil {
		return err
	}
	state := loadState(cfgDir)
	nowMs := now.UnixMilli()

	habitsPath := filepath.Join(cfg.VaultPath, "Health", "Daily Habits.md")
	habitsInfo, err := os.Stat(habitsPath)
	if err != nil {
		return fmt.Errorf("stat %s: %w", habitsPath, err)
	}
	habitsRaw, err := os.ReadFile(habitsPath)
	if err != nil {
		return fmt.Errorf("read %s: %w", habitsPath, err)
	}
	table, err := vault.ParseHabitTable(string(habitsRaw))
	if err != nil {
		return fmt.Errorf("parse %s: %w", habitsPath, err)
	}

	req := syncmodel.SyncRequest{
		Since:  state.Cursor,
		Device: "vault",
	}
	if !dryRun {
		req.Habits = append(
			table.ToSyncHabits(cfg.HabitSkipWeekdays, nowMs),
			removedHabits(state.Habits, table.Columns, nowMs)...,
		)
		if deps.claudeUsage != nil {
			if text, err := deps.claudeUsage(); err == nil {
				usage, err := claudeUsageHabit(text, now)
				if err != nil {
					fmt.Fprintf(errOut, "claude usage: %v\n", err)
				} else {
					req.Habits = append(req.Habits, usage)
					req.HabitEntries = append(req.HabitEntries, claudeWeekEntries(usage, now)...)
				}
			} else if !errors.Is(err, exec.ErrNotFound) {
				fmt.Fprintf(errOut, "claude usage: %v\n", err)
			}
		}
	}

	resp, err := post(cfg.ServerURL, token, req)
	if err != nil {
		// Exit quietly when offline.
		state.LastError = err.Error()
		if !dryRun {
			_ = saveState(cfgDir, state)
		}
		fmt.Fprintf(errOut, "offline or sync error (will retry): %v\n", err)
		return nil
	}

	mergedReminders := mergeRemindersCache(state.Reminders, resp.Reminders, resp.FullResync)
	mergedEntries := mergeEntriesCache(state.Entries, resp.HabitEntries)
	mergedJournal := mergeJournalCache(state.JournalEntries, resp.JournalEntries, resp.FullResync)

	cutoffDate := now.AddDate(0, 0, -14).Format("2006-01-02")
	mergeRes := vault.ThreeWayMerge(table, mergedEntries, state.LastMerged, cutoffDate, nowMs)

	if len(mergeRes.ToPush) > 0 && !dryRun {
		pushResp, err := post(cfg.ServerURL, token, syncmodel.SyncRequest{
			Since:        resp.Cursor,
			Device:       "vault",
			HabitEntries: mergeRes.ToPush,
		})
		if err != nil {
			return err
		}
		resp.Cursor = pushResp.Cursor
		mergedReminders = mergeRemindersCache(mergedReminders, pushResp.Reminders, pushResp.FullResync)
		mergedEntries = mergeEntriesCache(mergedEntries, pushResp.HabitEntries)
	}

	remindersPath := filepath.Join(cfg.VaultPath, "Planning", "Reminders.md")
	remindersMD := vault.RenderRemindersMarkdown(mergedReminders, now)
	existingRemRaw, remReadErr := os.ReadFile(remindersPath)
	remChanged := remReadErr != nil || string(existingRemRaw) != remindersMD

	if dryRun {
		fmt.Fprintf(out, "[dry-run] to_push=%d conflicts=%d\n", len(mergeRes.ToPush), mergeRes.ConflictCount)
		for _, c := range mergeRes.Conflicts {
			fmt.Fprintf(out, "[dry-run] conflict: date=%s habit=%q vault=%q server=%q\n",
				c.Date, c.HabitName, c.VaultValue, c.ServerValue)
		}
		if mergeRes.Changed {
			if diff := vault.UnifiedDiff("Health/Daily Habits.md", string(habitsRaw), mergeRes.UpdatedText, 2); diff != "" {
				fmt.Fprint(out, diff)
			}
		}
		if remChanged {
			oldRem := ""
			if remReadErr == nil {
				oldRem = string(existingRemRaw)
			}
			if diff := vault.UnifiedDiff("Planning/Reminders.md", oldRem, remindersMD, 2); diff != "" {
				fmt.Fprint(out, diff)
			}
		}
		if _, err := processJournalSync(cfg, token, true, now, &resp.Cursor, mergedJournal, state.JournalRetries, post, deps, out, errOut); err != nil {
			return err
		}
		return nil
	}

	if mergeRes.Changed {
		_, skipped, err := vault.WriteFileIfUnchanged(habitsPath, mergeRes.UpdatedText, habitsInfo.ModTime())
		if err != nil {
			return err
		}
		if skipped {
			fmt.Fprintln(errOut, "habits file changed on disk during sync; skipped write")
			return nil
		}
	}

	if remChanged {
		if err := os.MkdirAll(filepath.Dir(remindersPath), 0o755); err != nil {
			return err
		}
		var remMtime time.Time
		if info, err := os.Stat(remindersPath); err == nil {
			remMtime = info.ModTime()
		}
		if _, _, err := vault.WriteFileIfUnchanged(remindersPath, remindersMD, remMtime); err != nil {
			return err
		}
	}

	mergedJournal, err = processJournalSync(cfg, token, false, now, &resp.Cursor, mergedJournal, state.JournalRetries, post, deps, out, errOut)
	if err != nil {
		return err
	}

	state.Habits = table.ToSyncHabits(cfg.HabitSkipWeekdays, nowMs)
	state.Cursor = resp.Cursor
	state.LastSyncAt = now.Format(time.RFC3339)
	state.LastError = ""
	state.LastMerged = mergeRes.UpdatedState
	state.Reminders = mergedReminders
	state.Entries = mergedEntries
	state.JournalEntries = mergedJournal
	return saveState(cfgDir, state)
}

// removedHabits returns the habits of the last sync whose column is gone, as
// inactive. A table without any habit column looks damaged and removes nothing.
func removedHabits(last []syncmodel.Habit, cols []vault.HabitColumn, nowMs int64) []syncmodel.Habit {
	if len(cols) == 0 {
		return nil
	}
	var gone []syncmodel.Habit
	for _, h := range last {
		if !slices.ContainsFunc(cols, func(c vault.HabitColumn) bool { return c.ID == h.ID }) {
			h.Active = false
			h.UpdatedAt = nowMs
			gone = append(gone, h)
		}
	}
	return gone
}

func runAdd(cfgDir, title, due, at string) error {
	cfg, token, err := loadConfigAndToken(cfgDir)
	if err != nil {
		return err
	}
	id, err := newUUIDv4()
	if err != nil {
		return err
	}
	var duePtr, atPtr *string
	if due != "" {
		duePtr = &due
	}
	if at != "" {
		atPtr = &at
	}

	state := loadState(cfgDir)
	resp, err := postSync(cfg.ServerURL, token, syncmodel.SyncRequest{
		Since:  state.Cursor,
		Device: "vault",
		Reminders: []syncmodel.Reminder{{
			ID:         id,
			Title:      title,
			DueDate:    duePtr,
			RemindTime: atPtr,
			UpdatedAt:  time.Now().UnixMilli(),
		}},
	})
	if err != nil {
		return err
	}
	fmt.Printf("Added reminder %s (cursor=%d)\n", id, resp.Cursor)
	return nil
}

func runStatus(cfgDir string) error {
	state := loadState(cfgDir)
	fmt.Printf("last_sync_at: %s\n", state.LastSyncAt)
	fmt.Printf("cursor: %d\n", state.Cursor)
	fmt.Printf("reminders: %d\n", len(state.Reminders))
	fmt.Printf("entries: %d\n", len(state.Entries))
	if state.LastError != "" {
		fmt.Printf("last_error: %s\n", state.LastError)
	}
	return nil
}

func postSync(baseURL, token string, payload syncmodel.SyncRequest) (syncmodel.SyncResponse, error) {
	url := strings.TrimRight(baseURL, "/") + "/api/v1/sync"
	b, err := json.Marshal(payload)
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}
	req, err := http.NewRequest(http.MethodPost, url, bytes.NewReader(b))
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")

	client := &http.Client{Timeout: 20 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return syncmodel.SyncResponse{}, err
	}
	defer func() { _ = resp.Body.Close() }()
	respBytes, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK {
		return syncmodel.SyncResponse{}, errors.New(string(respBytes))
	}
	var out syncmodel.SyncResponse
	if err := json.Unmarshal(respBytes, &out); err != nil {
		return syncmodel.SyncResponse{}, err
	}
	return out, nil
}

func mergeRemindersCache(cur, incoming []syncmodel.Reminder, fullResync bool) []syncmodel.Reminder {
	byID := make(map[string]syncmodel.Reminder)
	if !fullResync {
		for _, r := range cur {
			byID[r.ID] = r
		}
	}
	for _, r := range incoming {
		byID[r.ID] = r
	}
	out := make([]syncmodel.Reminder, 0, len(byID))
	for _, r := range byID {
		out = append(out, r)
	}
	return out
}

func mergeEntriesCache(cur, incoming []syncmodel.HabitEntry) []syncmodel.HabitEntry {
	type key struct{ d, h string }
	byKey := make(map[key]syncmodel.HabitEntry)
	for _, e := range cur {
		byKey[key{e.Date, e.HabitID}] = e
	}
	for _, e := range incoming {
		byKey[key{e.Date, e.HabitID}] = e
	}
	out := make([]syncmodel.HabitEntry, 0, len(byKey))
	for _, e := range byKey {
		out = append(out, e)
	}
	return out
}

func newUUIDv4() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16]), nil
}

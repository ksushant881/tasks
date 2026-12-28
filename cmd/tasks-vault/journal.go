package main

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
	"github.com/ksushant881/tasks/internal/vault"
)

type journalDeps struct {
	downloadAudio func(baseURL, token, audioID, destPath string) error
	deleteAudio   func(baseURL, token, audioID string) error
	transcribe    func(audioPath string) (string, error)
	claudeUsage   func() (string, error) // nil: not used
}

func defaultJournalDeps() journalDeps {
	return journalDeps{
		downloadAudio: downloadAudioHTTP,
		deleteAudio:   deleteAudioHTTP,
		transcribe:    transcribeWithVibe,
		claudeUsage:   claudeUsageText,
	}
}

func vibeModelPath() (string, error) {
	appData := os.Getenv("APPDATA")
	if appData == "" {
		home, _ := os.UserHomeDir()
		appData = filepath.Join(home, "AppData", "Roaming")
	}
	cfgPath := filepath.Join(appData, "github.com.thewh1teagle.vibe", "app_config.json")
	b, err := os.ReadFile(cfgPath)
	if err != nil {
		return "", fmt.Errorf("read vibe config %s: %w", cfgPath, err)
	}
	var raw map[string]any
	if err := json.Unmarshal(b, &raw); err != nil {
		return "", fmt.Errorf("parse vibe config: %w", err)
	}
	mp, _ := raw["model.path"].(string)
	if mp == "" {
		return "", fmt.Errorf("model.path missing in %s", cfgPath)
	}
	if _, err := os.Stat(mp); err != nil {
		return "", fmt.Errorf("vibe model not found at %s: %w", mp, err)
	}
	return mp, nil
}

func transcribeWithVibe(audioPath string) (string, error) {
	modelPath, err := vibeModelPath()
	if err != nil {
		return "", err
	}
	localAppData := os.Getenv("LOCALAPPDATA")
	if localAppData == "" {
		home, _ := os.UserHomeDir()
		localAppData = filepath.Join(home, "AppData", "Local")
	}
	exe := filepath.Join(localAppData, "vibe", "vibe-server.exe")
	cmd := exec.Command(exe, "transcribe", "-l", "en", modelPath, audioPath)
	out, err := cmd.Output()
	if err != nil {
		var exitErr *exec.ExitError
		if ok := errorAs(err, &exitErr); ok {
			return "", fmt.Errorf("vibe transcribe failed: %w: %s", err, strings.TrimSpace(string(exitErr.Stderr)))
		}
		return "", fmt.Errorf("vibe transcribe failed: %w", err)
	}
	return strings.TrimSpace(string(out)), nil
}

func errorAs(err error, target **exec.ExitError) bool {
	if e, ok := err.(*exec.ExitError); ok {
		*target = e
		return true
	}
	return false
}

func downloadAudioHTTP(baseURL, token, audioID, destPath string) error {
	url := strings.TrimRight(baseURL, "/") + "/api/v1/audio/" + audioID
	req, err := http.NewRequest(http.MethodGet, url, nil)
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := (&http.Client{Timeout: 60 * time.Second}).Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("GET audio %s: HTTP %d", audioID, resp.StatusCode)
	}
	if err := os.MkdirAll(filepath.Dir(destPath), 0o755); err != nil {
		return err
	}
	tmp := destPath + ".tmp"
	f, err := os.Create(tmp)
	if err != nil {
		return err
	}
	if _, err := io.Copy(f, resp.Body); err != nil {
		_ = f.Close()
		_ = os.Remove(tmp)
		return err
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return os.Rename(tmp, destPath)
}

func deleteAudioHTTP(baseURL, token, audioID string) error {
	url := strings.TrimRight(baseURL, "/") + "/api/v1/audio/" + audioID
	req, err := http.NewRequest(http.MethodDelete, url, nil)
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := (&http.Client{Timeout: 15 * time.Second}).Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 300 && resp.StatusCode != http.StatusNotFound {
		return fmt.Errorf("DELETE audio %s: HTTP %d", audioID, resp.StatusCode)
	}
	return nil
}

func mergeJournalCache(existing, incoming []syncmodel.JournalEntry, fullResync bool) []syncmodel.JournalEntry {
	byID := make(map[string]syncmodel.JournalEntry, len(existing)+len(incoming))
	if !fullResync {
		for _, e := range existing {
			byID[e.ID] = e
		}
	}
	for _, e := range incoming {
		if prev, ok := byID[e.ID]; !ok || e.UpdatedAt >= prev.UpdatedAt {
			byID[e.ID] = e
		}
	}
	out := make([]syncmodel.JournalEntry, 0, len(byID))
	for _, e := range byID {
		out = append(out, e)
	}
	return out
}

func processJournalSync(
	cfg Config,
	token string,
	dryRun bool,
	now time.Time,
	cursor *int64,
	merged []syncmodel.JournalEntry,
	retries map[string]int,
	post postSyncFunc,
	deps journalDeps,
	out, errOut io.Writer,
) ([]syncmodel.JournalEntry, error) {
	if retries == nil {
		retries = map[string]int{}
	}
	hasIgnore, err := vault.HasAudioGitignore(cfg.VaultPath)
	if err != nil {
		return merged, err
	}
	if !hasIgnore {
		fmt.Fprintln(errOut, "journal audio skipped: add Journal/audio/ to .gitignore before downloading audio")
	}

	nowMs := now.UnixMilli()
	if hasIgnore && !dryRun {
		var toPush []syncmodel.JournalEntry
		var toDelete []string
		for i := range merged {
			e := &merged[i]
			if e.Deleted || e.AudioID == nil || e.TranscriptStatus != "pending" {
				continue
			}
			dest := filepath.Join(cfg.VaultPath, vault.AudioRelPath(e.Date, *e.AudioID))
			if _, statErr := os.Stat(dest); os.IsNotExist(statErr) {
				if err := deps.downloadAudio(cfg.ServerURL, token, *e.AudioID, dest); err != nil {
					retries[e.ID]++
					fmt.Fprintf(errOut, "journal audio download failed (%d/3) for %s: %v\n", retries[e.ID], e.ID, err)
					if retries[e.ID] >= 3 {
						e.TranscriptStatus = "failed"
						e.UpdatedAt = maxInt64(nowMs, e.UpdatedAt+1)
						toPush = append(toPush, *e)
					}
					continue
				}
			}
			transcript, err := deps.transcribe(dest)
			if err != nil {
				retries[e.ID]++
				fmt.Fprintf(errOut, "journal transcribe failed (%d/3) for %s: %v\n", retries[e.ID], e.ID, err)
				if retries[e.ID] >= 3 {
					e.TranscriptStatus = "failed"
					e.UpdatedAt = maxInt64(nowMs, e.UpdatedAt+1)
					toPush = append(toPush, *e)
				}
				continue
			}
			e.Text = transcript
			e.TranscriptStatus = "done"
			e.UpdatedAt = maxInt64(nowMs, e.UpdatedAt+1)
			toPush = append(toPush, *e)
			toDelete = append(toDelete, *e.AudioID)
			delete(retries, e.ID)
		}
		if len(toPush) > 0 {
			pushResp, err := post(cfg.ServerURL, token, syncmodel.SyncRequest{
				Since:          *cursor,
				Device:         "vault",
				JournalEntries: toPush,
			})
			if err != nil {
				return merged, err
			}
			*cursor = pushResp.Cursor
			merged = mergeJournalCache(merged, pushResp.JournalEntries, pushResp.FullResync)
			for _, aid := range toDelete {
				if err := deps.deleteAudio(cfg.ServerURL, token, aid); err != nil {
					fmt.Fprintf(errOut, "journal delete audio %s failed: %v\n", aid, err)
				}
			}
		}
	}

	dates := map[string]bool{}
	years := map[int]bool{}
	for _, e := range merged {
		if e.Deleted || len(e.Date) < 4 {
			continue
		}
		dates[e.Date] = true
		if e.Kind == "good_thing" {
			if y, err := strconv.Atoi(e.Date[:4]); err == nil {
				years[y] = true
			}
		}
	}

	for date := range dates {
		rel := filepath.ToSlash(filepath.Join("Journal", date[:4], date+".md"))
		abs := filepath.Join(cfg.VaultPath, rel)
		block := vault.RenderDailyJournalBlock(date, merged, time.Local)
		if err := applyOwnedBlock(abs, rel, block, dryRun, out); err != nil {
			return merged, err
		}
	}
	for year := range years {
		rel := fmt.Sprintf("Journal/Good things %d.md", year)
		abs := filepath.Join(cfg.VaultPath, rel)
		block := vault.RenderGoodThingsYearBlock(year, merged)
		if err := applyOwnedBlock(abs, rel, block, dryRun, out); err != nil {
			return merged, err
		}
	}
	return merged, nil
}

func applyOwnedBlock(absPath, relPath, block string, dryRun bool, out io.Writer) error {
	existingBytes, readErr := os.ReadFile(absPath)
	existing := ""
	if readErr == nil {
		existing = string(existingBytes)
	}
	updated := vault.SpliceOwnedBlock(existing, block)
	if readErr == nil && existing == updated {
		return nil
	}
	if dryRun {
		if diff := vault.UnifiedDiff(relPath, existing, updated, 2); diff != "" {
			fmt.Fprint(out, diff)
		}
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(absPath), 0o755); err != nil {
		return err
	}
	var mtime time.Time
	if info, err := os.Stat(absPath); err == nil {
		mtime = info.ModTime()
	}
	_, _, err := vault.WriteFileIfUnchanged(absPath, updated, mtime)
	return err
}

func maxInt64(a, b int64) int64 {
	if a > b {
		return a
	}
	return b
}

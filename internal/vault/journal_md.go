package vault

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

const (
	JournalBlockStart = "<!-- tasks:journal:start -->"
	JournalBlockEnd   = "<!-- tasks:journal:end -->"
)

// HasAudioGitignore reports whether <vaultPath>/.gitignore ignores Journal/audio/.
func HasAudioGitignore(vaultPath string) (bool, error) {
	p := filepath.Join(vaultPath, ".gitignore")
	b, err := os.ReadFile(p)
	if err != nil {
		if os.IsNotExist(err) {
			return false, nil
		}
		return false, err
	}
	for _, line := range strings.Split(strings.ReplaceAll(string(b), "\r\n", "\n"), "\n") {
		trimmed := strings.TrimSpace(line)
		if trimmed == "" || strings.HasPrefix(trimmed, "#") {
			continue
		}
		if trimmed == "Journal/audio/" || trimmed == "Journal/audio" || trimmed == "/Journal/audio/" || trimmed == "/Journal/audio" {
			return true, nil
		}
	}
	return false, nil
}

// AudioRelPath returns the vault-relative path for a journal audio file.
func AudioRelPath(date, audioID string) string {
	short := audioID
	if len(short) > 8 {
		short = short[:8]
	}
	return fmt.Sprintf("Journal/audio/%s-%s.m4a", date, short)
}

// RenderDailyJournalBlock formats the owned block for Journal/YYYY/YYYY-MM-DD.md.
func RenderDailyJournalBlock(date string, entries []syncmodel.JournalEntry, loc *time.Location) string {
	if loc == nil {
		loc = time.Local
	}
	var day []syncmodel.JournalEntry
	for _, e := range entries {
		if !e.Deleted && e.Date == date {
			day = append(day, e)
		}
	}
	sort.Slice(day, func(i, j int) bool {
		if day[i].CreatedAt != day[j].CreatedAt {
			return day[i].CreatedAt < day[j].CreatedAt
		}
		return day[i].ID < day[j].ID
	})

	var b strings.Builder
	b.WriteString(JournalBlockStart)
	b.WriteByte('\n')
	for _, e := range day {
		hhmm := time.UnixMilli(e.CreatedAt).In(loc).Format("15:04")
		text := strings.TrimSpace(e.Text)
		if text == "" && e.AudioID != nil {
			text = fmt.Sprintf("(voice note, status: %s, %s)", e.TranscriptStatus, AudioRelPath(e.Date, *e.AudioID))
		}
		// Only transcribed notes are embedded: their audio has been downloaded
		// into the vault, so the link is never broken.
		if e.AudioID != nil && e.TranscriptStatus == "done" {
			text += fmt.Sprintf(" ![[%s]]", AudioRelPath(e.Date, *e.AudioID))
		}
		if e.Kind == "good_thing" {
			fmt.Fprintf(&b, "- %s [good thing] %s\n", hhmm, text)
		} else {
			fmt.Fprintf(&b, "- %s %s\n", hhmm, text)
		}
	}
	b.WriteString(JournalBlockEnd)
	return b.String()
}

// RenderGoodThingsYearBlock formats the owned block for Journal/Good things YYYY.md.
func RenderGoodThingsYearBlock(year int, entries []syncmodel.JournalEntry) string {
	prefix := fmt.Sprintf("%04d-", year)
	var items []syncmodel.JournalEntry
	for _, e := range entries {
		if !e.Deleted && e.Kind == "good_thing" && strings.HasPrefix(e.Date, prefix) && strings.TrimSpace(e.Text) != "" {
			items = append(items, e)
		}
	}
	sort.Slice(items, func(i, j int) bool {
		if items[i].Date != items[j].Date {
			return items[i].Date < items[j].Date
		}
		if items[i].CreatedAt != items[j].CreatedAt {
			return items[i].CreatedAt < items[j].CreatedAt
		}
		return items[i].ID < items[j].ID
	})

	var b strings.Builder
	b.WriteString(JournalBlockStart)
	b.WriteByte('\n')
	curMonth := ""
	for _, e := range items {
		t, err := time.Parse("2006-01-02", e.Date)
		month := ""
		if err == nil {
			month = t.Month().String()
		}
		if month != "" && month != curMonth {
			if curMonth != "" {
				b.WriteByte('\n')
			}
			fmt.Fprintf(&b, "### %s\n", month)
			curMonth = month
		}
		fmt.Fprintf(&b, "- %s: %s\n", e.Date, strings.TrimSpace(e.Text))
	}
	b.WriteString(JournalBlockEnd)
	return b.String()
}

// SpliceOwnedBlock replaces the owned journal block in existing text,
// preserving all bytes before and after the markers verbatim.
func SpliceOwnedBlock(existing, block string) string {
	startIdx := strings.Index(existing, JournalBlockStart)
	if startIdx >= 0 {
		endIdx := strings.Index(existing[startIdx:], JournalBlockEnd)
		if endIdx >= 0 {
			endAbs := startIdx + endIdx + len(JournalBlockEnd)
			return existing[:startIdx] + block + existing[endAbs:]
		}
	}
	if existing == "" {
		return block + "\n"
	}
	if strings.HasSuffix(existing, "\n\n") || strings.HasSuffix(existing, "\r\n\r\n") {
		return existing + block + "\n"
	}
	if strings.HasSuffix(existing, "\n") {
		return existing + "\n" + block + "\n"
	}
	return existing + "\n\n" + block + "\n"
}

package vault

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

func TestHasAudioGitignore(t *testing.T) {
	dir := t.TempDir()
	ok, err := HasAudioGitignore(dir)
	if err != nil || ok {
		t.Fatalf("expected false,nil when .gitignore missing; got ok=%v err=%v", ok, err)
	}

	if err := os.WriteFile(filepath.Join(dir, ".gitignore"), []byte("# comment\n.obsidian/\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	ok, err = HasAudioGitignore(dir)
	if err != nil || ok {
		t.Fatalf("expected false when Journal/audio/ missing; got ok=%v err=%v", ok, err)
	}

	if err := os.WriteFile(filepath.Join(dir, ".gitignore"), []byte(".obsidian/\nJournal/audio/\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	ok, err = HasAudioGitignore(dir)
	if err != nil || !ok {
		t.Fatalf("expected true when Journal/audio/ present; got ok=%v err=%v", ok, err)
	}
}

func TestSpliceOwnedBlockPreservesBytesOutside(t *testing.T) {
	prefix := "---\ntags: [daily]\n---\nMy morning notes.\r\n\r\n"
	suffix := "\r\n## Evening\nKeep this exact trailing text  \n"
	initial := prefix + JournalBlockStart + "\nold content\n" + JournalBlockEnd + suffix

	newBlock := JournalBlockStart + "\n- 09:00 Fresh entry\n" + JournalBlockEnd
	got := SpliceOwnedBlock(initial, newBlock)

	want := prefix + newBlock + suffix
	if got != want {
		t.Fatalf("mismatch:\ngot:  %q\nwant: %q", got, want)
	}
}

func TestSpliceOwnedBlockAppendsWhenMarkersAbsent(t *testing.T) {
	existing := "# 2026-12-22\n\nManual note here."
	block := JournalBlockStart + "\n- 10:00 Hello\n" + JournalBlockEnd
	got := SpliceOwnedBlock(existing, block)
	if !strings.HasPrefix(got, existing) {
		t.Fatalf("expected existing prefix preserved, got %q", got)
	}
	if !strings.Contains(got, block) {
		t.Fatalf("expected block appended, got %q", got)
	}
}

func TestRenderDailyAndGoodThingsBlocks(t *testing.T) {
	aid := "11111111-2222-4333-8444-555555555555"
	ts1 := time.Date(2026, 12, 22, 9, 15, 0, 0, time.UTC).UnixMilli()
	ts2 := time.Date(2026, 12, 22, 20, 30, 0, 0, time.UTC).UnixMilli()

	entries := []syncmodel.JournalEntry{
		{
			ID:               "j1",
			Kind:             "journal",
			Date:             "2026-12-22",
			CreatedAt:        ts1,
			Text:             "Finished the morning run.",
			AudioID:          &aid,
			TranscriptStatus: "done",
		},
		{
			ID:        "j2",
			Kind:      "good_thing",
			Date:      "2026-12-22",
			CreatedAt: ts2,
			Text:      "Great dinner with family",
		},
		{
			ID:        "j3",
			Kind:      "good_thing",
			Date:      "2026-12-22",
			CreatedAt: ts2 + 1000,
			Text:      "Should not appear",
			Deleted:   true,
		},
	}

	daily := RenderDailyJournalBlock("2026-12-22", entries, time.UTC)
	if !strings.Contains(daily, "- 09:15 Finished the morning run.") {
		t.Fatalf("missing transcribed entry: %s", daily)
	}
	if !strings.Contains(daily, "- 20:30 [good thing] Great dinner with family") {
		t.Fatalf("missing good thing: %s", daily)
	}
	if strings.Contains(daily, "Should not appear") {
		t.Fatalf("deleted entry must not appear: %s", daily)
	}

	yearly := RenderGoodThingsYearBlock(2026, entries)
	if !strings.Contains(yearly, "### December") || !strings.Contains(yearly, "- 2026-12-22: Great dinner with family") {
		t.Fatalf("unexpected yearly block: %s", yearly)
	}
	if strings.Contains(yearly, "Finished the morning run") || strings.Contains(yearly, "Should not appear") {
		t.Fatalf("unexpected entry in yearly good things: %s", yearly)
	}
}

func TestDailyBlockEmbedsTranscribedAudioOnly(t *testing.T) {
	doneID := "11111111-1111-4111-8111-111111111111"
	pendingID := "22222222-2222-4222-8222-222222222222"
	base := time.Date(2026, 12, 23, 8, 0, 0, 0, time.UTC).UnixMilli()
	entries := []syncmodel.JournalEntry{
		{ID: "a", Kind: "journal", Date: "2026-12-23", CreatedAt: base, Text: "Walked to work.", AudioID: &doneID, TranscriptStatus: "done"},
		{ID: "b", Kind: "journal", Date: "2026-12-23", CreatedAt: base + 60_000, AudioID: &pendingID, TranscriptStatus: "pending"},
		{ID: "c", Kind: "journal", Date: "2026-12-23", CreatedAt: base + 120_000, Text: "Typed only.", TranscriptStatus: "none"},
	}
	daily := RenderDailyJournalBlock("2026-12-23", entries, time.UTC)
	if !strings.Contains(daily, "- 08:00 Walked to work. ![[Journal/audio/2026-12-23-11111111.m4a]]") {
		t.Fatalf("transcribed voice note must embed its audio: %s", daily)
	}
	if strings.Contains(daily, "![[Journal/audio/2026-12-23-22222222.m4a]]") {
		t.Fatalf("pending audio is not downloaded yet and must not be embedded: %s", daily)
	}
	if !strings.Contains(daily, "- 08:02 Typed only.\n") {
		t.Fatalf("typed entry must have no embed: %s", daily)
	}
}

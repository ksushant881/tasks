package vault

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

const fixtureHabits = "# Daily Habits\r\n\r\nIntro note stays intact.\r\n\r\n## Log\r\n\r\n| Date | Gym | Water (2.5 L) | Weight (kg) | Notes |\r\n| :--- | :---: | :---: | :---: | :--- |\r\n| 2026-12-16 | x | | 71.40 | Rest day notes |\r\n| 2026-12-18 | | x | | Feeling good |\r\n\r\nFooter prose stays intact.\r\n"

func TestParseHabitTableAndSlugs(t *testing.T) {
	tbl, err := ParseHabitTable(fixtureHabits)
	if err != nil {
		t.Fatalf("ParseHabitTable: %v", err)
	}
	if len(tbl.Columns) != 3 {
		t.Fatalf("expected 3 habit columns, got %d", len(tbl.Columns))
	}
	if tbl.Columns[0].ID != "gym" || tbl.Columns[0].Kind != "check" {
		t.Fatalf("unexpected col 0: %+v", tbl.Columns[0])
	}
	if tbl.Columns[1].ID != "water-2-5-l" || tbl.Columns[1].Kind != "check" {
		t.Fatalf("unexpected col 1: %+v", tbl.Columns[1])
	}
	if tbl.Columns[2].ID != "weight-kg" || tbl.Columns[2].Kind != "number" {
		t.Fatalf("unexpected col 2: %+v", tbl.Columns[2])
	}
}

func TestThreeWayMergeAndBytePreservation(t *testing.T) {
	tbl, err := ParseHabitTable(fixtureHabits)
	if err != nil {
		t.Fatalf("ParseHabitTable: %v", err)
	}

	// Base state: on 2026-12-16 gym='x', water=''; on 2026-12-18 gym='', water=''.
	// Vault changed 2026-12-18 water -> 'x'.
	// Server changed 2026-12-18 gym -> 'x', and added new row 2026-12-17 gym='x'.
	// Conflict on 2026-12-16 weight-kg: base='71.00', vault='71.40', server='71.20' -> vault wins.
	base := map[string]map[string]string{
		"2026-12-16": {"gym": "x", "water-2-5-l": "", "weight-kg": "71.00"},
		"2026-12-18": {"gym": "", "water-2-5-l": "", "weight-kg": ""},
	}
	server := []syncmodel.HabitEntry{
		{Date: "2026-12-16", HabitID: "gym", Value: "x"},
		{Date: "2026-12-16", HabitID: "weight-kg", Value: "71.20"},
		{Date: "2026-12-17", HabitID: "gym", Value: "x"},
		{Date: "2026-12-18", HabitID: "gym", Value: "x"},
		{Date: "2026-12-18", HabitID: "water-2-5-l", Value: ""},
	}

	res := ThreeWayMerge(tbl, server, base, "2026-12-05", 5000)
	if !res.Changed {
		t.Fatalf("expected table to change")
	}
	if res.ConflictCount != 1 {
		t.Fatalf("expected 1 conflict, got %d", res.ConflictCount)
	}
	if !strings.Contains(res.UpdatedText, "\r\n") {
		t.Fatalf("expected CRLF line endings preserved")
	}
	if !strings.Contains(res.UpdatedText, "Intro note stays intact.") || !strings.Contains(res.UpdatedText, "Footer prose stays intact.") {
		t.Fatalf("surrounding prose modified")
	}
	if !strings.Contains(res.UpdatedText, "| 2026-12-16 | x | | 71.40 | Rest day notes |") {
		t.Fatalf("untouched 2026-12-16 line was modified:\n%s", res.UpdatedText)
	}
	if !strings.Contains(res.UpdatedText, "| 2026-12-17 | x |  |  |  |") {
		t.Fatalf("missing 2026-12-17 inserted row:\n%s", res.UpdatedText)
	}
	if !strings.Contains(res.UpdatedText, "| 2026-12-18 | x | x |  | Feeling good |") {
		t.Fatalf("expected 2026-12-18 gym updated and Notes preserved:\n%s", res.UpdatedText)
	}

	// Row order: 2026-12-16 < 2026-12-17 < 2026-12-18.
	idx16 := strings.Index(res.UpdatedText, "2026-12-16")
	idx17 := strings.Index(res.UpdatedText, "2026-12-17")
	idx18 := strings.Index(res.UpdatedText, "2026-12-18")
	if !(idx16 < idx17 && idx17 < idx18) {
		t.Fatalf("rows out of date order: %d, %d, %d", idx16, idx17, idx18)
	}

	// ToPush must contain 2026-12-18 water-2-5-l='x' and 2026-12-16 weight-kg='71.40'.
	pushed := make(map[string]string)
	for _, e := range res.ToPush {
		pushed[e.Date+":"+e.HabitID] = e.Value
	}
	if pushed["2026-12-18:water-2-5-l"] != "x" || pushed["2026-12-16:weight-kg"] != "71.40" {
		t.Fatalf("unexpected push list: %+v", pushed)
	}
}

func TestWriteFileSkipsWhenMtimeChanged(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "habits.md")
	if err := os.WriteFile(path, []byte("initial"), 0o600); err != nil {
		t.Fatalf("write: %v", err)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatalf("stat: %v", err)
	}

	// Simulate Obsidian saving a newer version.
	newTime := info.ModTime().Add(2 * time.Second)
	if err := os.Chtimes(path, newTime, newTime); err != nil {
		t.Fatalf("chtimes: %v", err)
	}

	wrote, skipped, err := WriteFileIfUnchanged(path, "updated", info.ModTime())
	if err != nil {
		t.Fatalf("WriteFileIfUnchanged: %v", err)
	}
	if wrote || !skipped {
		t.Fatalf("expected skipped=true, wrote=false; got wrote=%v skipped=%v", wrote, skipped)
	}
	data, _ := os.ReadFile(path)
	if string(data) != "initial" {
		t.Fatalf("file was overwritten despite mtime change")
	}
}

func TestRenderRemindersMarkdown(t *testing.T) {
	now := time.Date(2026, 12, 18, 14, 0, 0, 0, time.UTC)
	dOverdue := "2026-12-17"
	dToday := "2026-12-18"
	t17 := "17:00"
	doneAt := now.Add(-24 * time.Hour).UnixMilli()

	md := RenderRemindersMarkdown([]syncmodel.Reminder{
		{ID: "1", Title: "Pay [[bill]]", DueDate: &dOverdue},
		{ID: "2", Title: "Call bank", DueDate: &dToday, RemindTime: &t17},
		{ID: "3", Title: "Someday task"},
		{ID: "4", Title: "Finished", CompletedAt: &doneAt},
	}, now)

	if strings.Contains(md, "[[") || strings.Contains(md, "]]") {
		t.Fatalf("wiki-links must be stripped: %s", md)
	}
	if !strings.Contains(md, "- [ ] Pay bill (2026-12-17 (Thu))") {
		t.Fatalf("missing overdue item:\n%s", md)
	}
	if !strings.Contains(md, "- [ ] Call bank (2026-12-18 (Fri) 17:00)") {
		t.Fatalf("missing today item:\n%s", md)
	}
	if !strings.Contains(md, "- [x] Finished") {
		t.Fatalf("missing done item:\n%s", md)
	}
}

func TestRemindersGoldenFile(t *testing.T) {
	now := time.Date(2026, 12, 18, 14, 0, 0, 0, time.UTC)
	dOverdue := "2026-12-17"
	dToday := "2026-12-18"
	dNext30 := "2027-01-05"
	dLater := "2027-12-18"
	t17 := "17:00"
	doneAt := now.Add(-24 * time.Hour).UnixMilli()

	got := RenderRemindersMarkdown([]syncmodel.Reminder{
		{ID: "1", Title: "Pay [[bill]]", DueDate: &dOverdue},
		{ID: "2", Title: "Call bank", DueDate: &dToday, RemindTime: &t17},
		{ID: "7", Title: "Buy milk"},
		{ID: "3", Title: "Renew pass", DueDate: &dNext30},
		{ID: "4", Title: "Annual checkup", DueDate: &dLater},
		{ID: "5", Title: "Someday task", Someday: true},
		{ID: "6", Title: "Finished", CompletedAt: &doneAt},
	}, now)

	wantBytes, err := os.ReadFile(filepath.Join("testdata", "reminders_golden.md"))
	if err != nil {
		t.Fatalf("read golden: %v", err)
	}
	want := strings.ReplaceAll(string(wantBytes), "\r\n", "\n")
	if got != want {
		t.Fatalf("golden mismatch:\ngot:\n%s\nwant:\n%s", got, want)
	}
}

func TestCRLFUnchangedAndSkipDash(t *testing.T) {
	crlfInput := "# Daily Habits\r\n\r\n## Log\r\n\r\n| Date | Gym | Weight (kg) | Notes |\r\n| :--- | :---: | :---: | :--- |\r\n| 2026-12-18 | - | 71.40 | Tuesday closed |\r\n\r\nEnd prose.\r\n"
	tbl, err := ParseHabitTable(crlfInput)
	if err != nil {
		t.Fatalf("ParseHabitTable: %v", err)
	}
	if tbl.CellsByDate["2026-12-18"][1] != "-" {
		t.Fatalf("expected '-' skip value, got %q", tbl.CellsByDate["2026-12-18"][1])
	}

	base := map[string]map[string]string{
		"2026-12-18": {"gym": "-", "weight-kg": "71.40"},
	}
	server := []syncmodel.HabitEntry{
		{Date: "2026-12-18", HabitID: "gym", Value: "-"},
		{Date: "2026-12-18", HabitID: "weight-kg", Value: "71.40"},
	}
	res := ThreeWayMerge(tbl, server, base, "2026-12-05", 5000)
	if res.Changed || len(res.ToPush) != 0 {
		t.Fatalf("expected no changes on identical state, got changed=%v push=%v", res.Changed, res.ToPush)
	}
}

func TestMergeCellClearedAndEndRowInsert(t *testing.T) {
	input := "# Daily Habits\r\n\r\n## Log\r\n\r\n| Date | Gym | Water | Notes |\r\n| :--- | :---: | :---: | :--- |\r\n| 2026-12-16 | x | | Note A |\r\n\r\nAfter table prose.\r\n"
	tbl, err := ParseHabitTable(input)
	if err != nil {
		t.Fatalf("ParseHabitTable: %v", err)
	}

	// Base had gym='x', water='x' on 2026-12-16.
	// Vault cleared water -> '' (only vault changed -> push '').
	// Server cleared gym -> '' (only server changed -> clear cell in table).
	// Server added 2026-12-18 water='x' (insert at end before trailing prose).
	base := map[string]map[string]string{
		"2026-12-16": {"gym": "x", "water": "x"},
	}
	server := []syncmodel.HabitEntry{
		{Date: "2026-12-16", HabitID: "gym", Value: ""},
		{Date: "2026-12-16", HabitID: "water", Value: "x"},
		{Date: "2026-12-18", HabitID: "water", Value: "x"},
	}

	res := ThreeWayMerge(tbl, server, base, "2026-12-05", 5000)
	if !res.Changed {
		t.Fatalf("expected table change")
	}
	if !strings.Contains(res.UpdatedText, "| 2026-12-16 |  |  | Note A |") {
		t.Fatalf("expected gym cleared and Notes preserved:\n%s", res.UpdatedText)
	}
	if !strings.Contains(res.UpdatedText, "| 2026-12-18 |  | x |  |\r\n\r\nAfter table prose.") {
		t.Fatalf("expected 2026-12-18 inserted at end before trailing prose:\n%s", res.UpdatedText)
	}
	if len(res.ToPush) != 1 || res.ToPush[0].HabitID != "water" || res.ToPush[0].Value != "" {
		t.Fatalf("expected cleared water cell pushed, got %+v", res.ToPush)
	}
}

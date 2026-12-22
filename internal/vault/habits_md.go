package vault

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

var nonAlnumRegex = regexp.MustCompile(`[^a-z0-9]+`)

// Slugify converts a habit column header into a stable habit ID.
func Slugify(header string) string {
	s := strings.ToLower(strings.TrimSpace(header))
	s = nonAlnumRegex.ReplaceAllString(s, "-")
	return strings.Trim(s, "-")
}

// HabitColumn describes a habit column parsed from the ## Log table.
type HabitColumn struct {
	Index int
	Name  string
	ID    string
	Kind  string // "check" | "number"
}

// HabitTable represents the parsed ## Log table alongside raw file lines.
type HabitTable struct {
	Lines       []string
	LineEnding  string
	HeaderLine  int
	SepLine     int
	EndLine     int // exclusive
	DateCol     int
	NotesCol    int
	ColCount    int
	Columns     []HabitColumn
	RowsByDate  map[string]int      // date -> line index
	CellsByDate map[string][]string // date -> trimmed cell values
}

// ParseHabitTable parses the ## Log markdown table from Daily Habits content.
func ParseHabitTable(content string) (*HabitTable, error) {
	lineEnding := "\n"
	if strings.Contains(content, "\r\n") {
		lineEnding = "\r\n"
	}
	normalized := strings.ReplaceAll(content, "\r\n", "\n")
	lines := strings.Split(normalized, "\n")

	logIdx := -1
	for i, line := range lines {
		if strings.TrimSpace(line) == "## Log" {
			logIdx = i
			break
		}
	}
	if logIdx == -1 {
		return nil, fmt.Errorf("missing ## Log section")
	}

	headerIdx := -1
	for i := logIdx + 1; i < len(lines); i++ {
		trimmed := strings.TrimSpace(lines[i])
		if trimmed == "" {
			continue
		}
		if strings.HasPrefix(trimmed, "|") {
			headerIdx = i
			break
		}
		if strings.HasPrefix(trimmed, "#") {
			break
		}
	}
	if headerIdx == -1 || headerIdx+1 >= len(lines) {
		return nil, fmt.Errorf("missing markdown table under ## Log")
	}

	headers := splitRow(lines[headerIdx])
	dateCol := -1
	notesCol := -1
	var cols []HabitColumn
	pos := 0
	for i, h := range headers {
		switch strings.ToLower(h) {
		case "date":
			dateCol = i
		case "notes":
			notesCol = i
		default:
			kind := "check"
			if strings.EqualFold(h, "Weight (kg)") || strings.Contains(strings.ToLower(h), "weight") {
				kind = "number"
			}
			cols = append(cols, HabitColumn{
				Index: i,
				Name:  h,
				ID:    Slugify(h),
				Kind:  kind,
			})
			pos++
		}
	}
	if dateCol == -1 {
		return nil, fmt.Errorf("table missing Date column")
	}
	_ = pos

	rowsByDate := make(map[string]int)
	cellsByDate := make(map[string][]string)
	endIdx := headerIdx + 2
	for i := headerIdx + 2; i < len(lines); i++ {
		trimmed := strings.TrimSpace(lines[i])
		if !strings.HasPrefix(trimmed, "|") {
			break
		}
		cells := splitRow(lines[i])
		for len(cells) < len(headers) {
			cells = append(cells, "")
		}
		dateVal := cells[dateCol]
		if dateVal != "" {
			rowsByDate[dateVal] = i
			cellsByDate[dateVal] = cells
		}
		endIdx = i + 1
	}

	return &HabitTable{
		Lines:       lines,
		LineEnding:  lineEnding,
		HeaderLine:  headerIdx,
		SepLine:     headerIdx + 1,
		EndLine:     endIdx,
		DateCol:     dateCol,
		NotesCol:    notesCol,
		ColCount:    len(headers),
		Columns:     cols,
		RowsByDate:  rowsByDate,
		CellsByDate: cellsByDate,
	}, nil
}

// ToSyncHabits converts parsed columns into syncmodel.Habit items.
func (t *HabitTable) ToSyncHabits(skipMap map[string][]string, nowMs int64) []syncmodel.Habit {
	out := make([]syncmodel.Habit, len(t.Columns))
	for i, c := range t.Columns {
		skips := skipMap[c.ID]
		if skips == nil {
			skips = skipMap[c.Name]
		}
		if skips == nil {
			skips = []string{}
		}
		out[i] = syncmodel.Habit{
			ID:           c.ID,
			Name:         c.Name,
			Kind:         c.Kind,
			Position:     i,
			SkipWeekdays: skips,
			Active:       true,
			UpdatedAt:    nowMs,
		}
	}
	return out
}

// MergeConflict describes a cell where both vault and server changed to different values.
type MergeConflict struct {
	Date        string
	HabitID     string
	HabitName   string
	VaultValue  string
	ServerValue string
}

// MergeResult summarizes changes produced by ThreeWayMerge.
type MergeResult struct {
	ToPush        []syncmodel.HabitEntry
	UpdatedState  map[string]map[string]string
	UpdatedText   string
	Changed       bool
	ConflictCount int
	Conflicts     []MergeConflict
}

// ThreeWayMerge merges the last 14 days of habit entries between the vault table,
// server entries, and last-synced base state. Vault wins on conflicts.
func ThreeWayMerge(
	table *HabitTable,
	serverEntries []syncmodel.HabitEntry,
	baseState map[string]map[string]string,
	cutoffDate string,
	nowMs int64,
) MergeResult {
	serverByKey := make(map[string]map[string]string)
	for _, e := range serverEntries {
		if e.Date < cutoffDate {
			continue
		}
		m := serverByKey[e.Date]
		if m == nil {
			m = make(map[string]string)
			serverByKey[e.Date] = m
		}
		m[e.HabitID] = e.Value
	}

	datesSet := make(map[string]bool)
	for d := range table.RowsByDate {
		if d >= cutoffDate {
			datesSet[d] = true
		}
	}
	for d := range serverByKey {
		datesSet[d] = true
	}
	var dates []string
	for d := range datesSet {
		dates = append(dates, d)
	}
	sort.Strings(dates)

	newState := make(map[string]map[string]string)
	for d, m := range baseState {
		copyMap := make(map[string]string, len(m))
		for k, v := range m {
			copyMap[k] = v
		}
		newState[d] = copyMap
	}

	var toPush []syncmodel.HabitEntry
	var conflictList []MergeConflict
	conflicts := 0
	tableChanged := false
	modifiedRows := make(map[string][]string)

	for _, d := range dates {
		rowCells, hasRow := table.CellsByDate[d]
		if !hasRow {
			rowCells = make([]string, table.ColCount)
			rowCells[table.DateCol] = d
		} else {
			cp := make([]string, len(rowCells))
			copy(cp, rowCells)
			rowCells = cp
		}

		rowModified := false
		if newState[d] == nil {
			newState[d] = make(map[string]string)
		}

		for _, col := range table.Columns {
			vaultVal := ""
			if hasRow && col.Index < len(rowCells) {
				vaultVal = rowCells[col.Index]
			}
			serverVal := ""
			if sm := serverByKey[d]; sm != nil {
				serverVal = sm[col.ID]
			}
			baseVal := ""
			if bm := baseState[d]; bm != nil {
				baseVal = bm[col.ID]
			}

			var merged string
			switch {
			case vaultVal == serverVal:
				merged = vaultVal
			case vaultVal != baseVal && serverVal == baseVal:
				merged = vaultVal
				toPush = append(toPush, syncmodel.HabitEntry{
					Date:      d,
					HabitID:   col.ID,
					Value:     vaultVal,
					UpdatedAt: nowMs,
				})
			case vaultVal == baseVal && serverVal != baseVal:
				merged = serverVal
				rowCells[col.Index] = serverVal
				rowModified = true
			default:
				// Both changed to different values: vault wins.
				merged = vaultVal
				conflicts++
				conflictList = append(conflictList, MergeConflict{
					Date:        d,
					HabitID:     col.ID,
					HabitName:   col.Name,
					VaultValue:  vaultVal,
					ServerValue: serverVal,
				})
				toPush = append(toPush, syncmodel.HabitEntry{
					Date:      d,
					HabitID:   col.ID,
					Value:     vaultVal,
					UpdatedAt: nowMs,
				})
			}
			newState[d][col.ID] = merged
		}

		if rowModified || (!hasRow && hasAnyHabitValue(rowCells, table.Columns)) {
			modifiedRows[d] = rowCells
			tableChanged = true
		}
	}

	if !tableChanged {
		return MergeResult{
			ToPush:        toPush,
			UpdatedState:  newState,
			Changed:       false,
			ConflictCount: conflicts,
			Conflicts:     conflictList,
		}
	}

	outLines := make([]string, len(table.Lines))
	copy(outLines, table.Lines)

	var insertDates []string
	for d, cells := range modifiedRows {
		if lineIdx, exists := table.RowsByDate[d]; exists {
			outLines[lineIdx] = replaceChangedCells(outLines[lineIdx], cells, table.Columns)
		} else {
			insertDates = append(insertDates, d)
		}
	}
	sort.Strings(insertDates)

	for _, d := range insertDates {
		newRow := formatRow(modifiedRows[d])
		insertAt := table.EndLine
		for i := table.HeaderLine + 2; i < table.EndLine; i++ {
			existingCells := splitRow(outLines[i])
			if table.DateCol < len(existingCells) && existingCells[table.DateCol] > d {
				insertAt = i
				break
			}
		}
		outLines = append(outLines[:insertAt], append([]string{newRow}, outLines[insertAt:]...)...)
		table.EndLine++
	}

	return MergeResult{
		ToPush:        toPush,
		UpdatedState:  newState,
		UpdatedText:   strings.Join(outLines, table.LineEnding),
		Changed:       true,
		ConflictCount: conflicts,
		Conflicts:     conflictList,
	}
}

// WriteFileIfUnchanged writes content atomically if the file's mtime has not changed
// since [expectedMtime]. Returns (wrote, skippedDueToMtime, err).
func WriteFileIfUnchanged(path string, content string, expectedMtime time.Time) (bool, bool, error) {
	info, err := os.Stat(path)
	if err == nil && !info.ModTime().Equal(expectedMtime) {
		return false, true, nil
	}

	dir := filepath.Dir(path)
	tmp, err := os.CreateTemp(dir, ".tasks-vault-*.tmp")
	if err != nil {
		return false, false, fmt.Errorf("create temp file: %w", err)
	}
	tmpName := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpName)
		}
	}()

	if _, err := tmp.WriteString(content); err != nil {
		_ = tmp.Close()
		return false, false, fmt.Errorf("write temp file: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return false, false, fmt.Errorf("close temp file: %w", err)
	}

	// Re-check mtime right before rename.
	if info2, err2 := os.Stat(path); err2 == nil && !info2.ModTime().Equal(expectedMtime) {
		return false, true, nil
	}
	if err := os.Rename(tmpName, path); err != nil {
		return false, false, fmt.Errorf("rename temp file: %w", err)
	}
	cleanup = false
	return true, false, nil
}

func splitRow(line string) []string {
	trimmed := strings.TrimSpace(line)
	trimmed = strings.TrimPrefix(trimmed, "|")
	trimmed = strings.TrimSuffix(trimmed, "|")
	raw := strings.Split(trimmed, "|")
	out := make([]string, len(raw))
	for i, c := range raw {
		out[i] = strings.TrimSpace(c)
	}
	return out
}

func replaceChangedCells(origLine string, newCells []string, cols []HabitColumn) string {
	// Preserve exact spacing of untouched columns (especially Date and Notes).
	parts := strings.Split(origLine, "|")
	colSet := make(map[int]bool, len(cols))
	for _, c := range cols {
		colSet[c.Index] = true
	}
	for idx := range newCells {
		partIdx := idx + 1
		if partIdx < len(parts) && colSet[idx] {
			parts[partIdx] = " " + newCells[idx] + " "
		}
	}
	return strings.Join(parts, "|")
}

func formatRow(cells []string) string {
	return "| " + strings.Join(cells, " | ") + " |"
}

func hasAnyHabitValue(cells []string, cols []HabitColumn) bool {
	for _, c := range cols {
		if c.Index < len(cells) && cells[c.Index] != "" {
			return true
		}
	}
	return false
}

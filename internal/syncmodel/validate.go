package syncmodel

import (
	"fmt"
	"regexp"
	"strconv"
	"time"
	"unicode/utf8"
)

const (
	// MaxRowsPerSync is the maximum combined number of rows allowed in one sync request.
	MaxRowsPerSync = 1000
	// MaxTitleRunes is the maximum length of a reminder title in runes.
	MaxTitleRunes = 500
	// MaxNotesRunes is the maximum length of reminder notes in runes.
	MaxNotesRunes = 4000
	// MaxHabitNameRunes is the maximum length of a habit name in runes.
	MaxHabitNameRunes = 100
	// MaxHabitIDLen is the maximum byte length of a habit ID.
	MaxHabitIDLen = 64
	// MaxEntryValueRunes is the maximum length of a habit entry value in runes.
	MaxEntryValueRunes = 32
	// MaxJournalTextRunes is the maximum length of journal entry text in runes.
	MaxJournalTextRunes = 20000
	// MaxAudioSeconds is the maximum recording length (15 minutes).
	MaxAudioSeconds = 900
)

// IsValidUUIDv4 reports whether s is a valid UUIDv4 string.
func IsValidUUIDv4(s string) bool {
	return uuidV4Regex.MatchString(s)
}

var (
	uuidV4Regex     = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-4[0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$`)
	habitIDRegex    = regexp.MustCompile(`^[a-z0-9][a-z0-9-]{0,63}$`)
	entryValueRegex = regexp.MustCompile(`^(?:0|[1-9][0-9]{0,2})(?:\.[0-9]{1,2})?$`)
	validDays       = map[string]bool{
		"MON": true, "TUE": true, "WED": true, "THU": true,
		"FRI": true, "SAT": true, "SUN": true,
	}
)

// Validate checks all fields and limits on a SyncRequest before any database write.
func (r *SyncRequest) Validate() error {
	if r.Since < 0 {
		return fmt.Errorf("since must be >= 0")
	}
	total := len(r.Reminders) + len(r.Habits) + len(r.HabitEntries) + len(r.JournalEntries)
	if total > MaxRowsPerSync {
		return fmt.Errorf("total rows %d exceeds limit of %d", total, MaxRowsPerSync)
	}
	for i, rem := range r.Reminders {
		if err := validateReminder(rem); err != nil {
			return fmt.Errorf("reminders[%d]: %w", i, err)
		}
	}
	for i, h := range r.Habits {
		if err := validateHabit(h); err != nil {
			return fmt.Errorf("habits[%d]: %w", i, err)
		}
	}
	for i, e := range r.HabitEntries {
		if err := validateHabitEntry(e); err != nil {
			return fmt.Errorf("habit_entries[%d]: %w", i, err)
		}
	}
	for i, j := range r.JournalEntries {
		if err := validateJournalEntry(j); err != nil {
			return fmt.Errorf("journal_entries[%d]: %w", i, err)
		}
	}
	return nil
}

func validateReminder(r Reminder) error {
	if !uuidV4Regex.MatchString(r.ID) {
		return fmt.Errorf("invalid uuid v4 id")
	}
	titleLen := utf8.RuneCountInString(r.Title)
	if titleLen < 1 || titleLen > MaxTitleRunes {
		return fmt.Errorf("title length must be between 1 and %d", MaxTitleRunes)
	}
	if utf8.RuneCountInString(r.Notes) > MaxNotesRunes {
		return fmt.Errorf("notes length exceeds %d", MaxNotesRunes)
	}
	if r.DueDate != nil {
		if !isValidDate(*r.DueDate) {
			return fmt.Errorf("invalid due_date %q", *r.DueDate)
		}
	}
	if r.Someday && r.DueDate != nil {
		return fmt.Errorf("someday requires due_date to be null")
	}
	if r.RemindTime != nil {
		if !isValidTime(*r.RemindTime) {
			return fmt.Errorf("invalid remind_time %q", *r.RemindTime)
		}
	}
	if r.UpdatedAt < 0 {
		return fmt.Errorf("updated_at must be >= 0")
	}
	return nil
}

func validateHabit(h Habit) error {
	if !habitIDRegex.MatchString(h.ID) {
		return fmt.Errorf("invalid habit id %q", h.ID)
	}
	nameLen := utf8.RuneCountInString(h.Name)
	if nameLen < 1 || nameLen > MaxHabitNameRunes {
		return fmt.Errorf("name length must be between 1 and %d", MaxHabitNameRunes)
	}
	if h.Kind != "check" && h.Kind != "number" {
		return fmt.Errorf("invalid kind %q", h.Kind)
	}
	if h.Position < 0 {
		return fmt.Errorf("position must be >= 0")
	}
	for _, d := range h.SkipWeekdays {
		if !validDays[d] {
			return fmt.Errorf("invalid weekday %q", d)
		}
	}
	if h.UpdatedAt < 0 {
		return fmt.Errorf("updated_at must be >= 0")
	}
	return nil
}

func validateHabitEntry(e HabitEntry) error {
	if !isValidDate(e.Date) {
		return fmt.Errorf("invalid date %q", e.Date)
	}
	if len(e.HabitID) == 0 || len(e.HabitID) > MaxHabitIDLen || !habitIDRegex.MatchString(e.HabitID) {
		return fmt.Errorf("invalid habit_id %q", e.HabitID)
	}
	if utf8.RuneCountInString(e.Value) > MaxEntryValueRunes || !isValidEntryValue(e.Value) {
		return fmt.Errorf("invalid habit_entry value %q", e.Value)
	}
	if e.UpdatedAt < 0 {
		return fmt.Errorf("updated_at must be >= 0")
	}
	return nil
}

func validateJournalEntry(j JournalEntry) error {
	if !uuidV4Regex.MatchString(j.ID) {
		return fmt.Errorf("invalid uuid v4 id")
	}
	if j.Kind != "journal" && j.Kind != "good_thing" {
		return fmt.Errorf("invalid kind %q", j.Kind)
	}
	if !isValidDate(j.Date) {
		return fmt.Errorf("invalid date %q", j.Date)
	}
	if j.CreatedAt < 0 || j.UpdatedAt < 0 {
		return fmt.Errorf("timestamps must be >= 0")
	}
	if utf8.RuneCountInString(j.Text) > MaxJournalTextRunes {
		return fmt.Errorf("text length exceeds %d", MaxJournalTextRunes)
	}
	if j.AudioID != nil && !uuidV4Regex.MatchString(*j.AudioID) {
		return fmt.Errorf("invalid audio_id")
	}
	if j.AudioSeconds != nil && (*j.AudioSeconds < 0 || *j.AudioSeconds > MaxAudioSeconds) {
		return fmt.Errorf("invalid audio_seconds")
	}
	switch j.TranscriptStatus {
	case "none", "pending", "done", "failed":
	default:
		return fmt.Errorf("invalid transcript_status %q", j.TranscriptStatus)
	}
	return nil
}

func isValidDate(s string) bool {
	if len(s) != 10 {
		return false
	}
	t, err := time.Parse("2006-01-02", s)
	if err != nil {
		return false
	}
	return t.Format("2006-01-02") == s
}

func isValidTime(s string) bool {
	if len(s) != 5 {
		return false
	}
	t, err := time.Parse("15:04", s)
	if err != nil {
		return false
	}
	return t.Format("15:04") == s
}

func isValidEntryValue(s string) bool {
	switch s {
	case "", "x", "-":
		return true
	}
	if !entryValueRegex.MatchString(s) {
		return false
	}
	v, err := strconv.ParseFloat(s, 64)
	return err == nil && v >= 0 && v <= 500
}

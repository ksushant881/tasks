package syncmodel

import "testing"

func TestValidateHabitEntryValue(t *testing.T) {
	valid := []string{"", "x", "-", "0", "71.45", "500", "500.00", "0.5", "123.4"}
	for _, val := range valid {
		req := SyncRequest{
			Device: "phone",
			HabitEntries: []HabitEntry{{
				Date:      "2026-12-18",
				HabitID:   "weight-kg",
				Value:     val,
				UpdatedAt: 1000,
			}},
		}
		if err := req.Validate(); err != nil {
			t.Errorf("expected value %q to be valid, got error: %v", val, err)
		}
	}

	invalid := []string{"-1", "500.01", "71.456", "abc", "NaN", "+10", "1e2", ".5", "71."}
	for _, val := range invalid {
		req := SyncRequest{
			Device: "phone",
			HabitEntries: []HabitEntry{{
				Date:      "2026-12-18",
				HabitID:   "weight-kg",
				Value:     val,
				UpdatedAt: 1000,
			}},
		}
		if err := req.Validate(); err == nil {
			t.Errorf("expected value %q to be invalid, got nil", val)
		}
	}
}

func TestValidateReminderSomeday(t *testing.T) {
	due := "2026-12-22"
	id := "11111111-1111-4111-8111-111111111111"

	// Valid: someday=true with due_date=nil
	if err := (&SyncRequest{
		Device: "phone",
		Reminders: []Reminder{{
			ID: id, Title: "Learn piano", Someday: true, UpdatedAt: 1000,
		}},
	}).Validate(); err != nil {
		t.Fatalf("expected someday without due_date to be valid, got %v", err)
	}

	// Valid: someday=false with due_date set
	if err := (&SyncRequest{
		Device: "phone",
		Reminders: []Reminder{{
			ID: id, Title: "Pay rent", DueDate: &due, Someday: false, UpdatedAt: 1000,
		}},
	}).Validate(); err != nil {
		t.Fatalf("expected due_date with someday=false to be valid, got %v", err)
	}

	// Invalid: someday=true with due_date set
	if err := (&SyncRequest{
		Device: "phone",
		Reminders: []Reminder{{
			ID: id, Title: "Bad", DueDate: &due, Someday: true, UpdatedAt: 1000,
		}},
	}).Validate(); err == nil {
		t.Fatal("expected someday=true with due_date to fail validation")
	}
}

func TestValidateJournalEntry(t *testing.T) {
	id := "11111111-1111-4111-8111-111111111111"
	audioID := "22222222-2222-4222-8222-222222222222"
	secs := 45

	if err := (&SyncRequest{
		Device: "phone",
		JournalEntries: []JournalEntry{{
			ID:               id,
			Kind:             "journal",
			Date:             "2026-12-22",
			CreatedAt:        1000,
			Text:             "Good day",
			AudioID:          &audioID,
			AudioSeconds:     &secs,
			TranscriptStatus: "pending",
			UpdatedAt:        1000,
		}},
	}).Validate(); err != nil {
		t.Fatalf("expected valid journal entry, got %v", err)
	}

	badCases := []JournalEntry{
		{ID: "bad", Kind: "journal", Date: "2026-12-22", TranscriptStatus: "none", UpdatedAt: 1},
		{ID: id, Kind: "note", Date: "2026-12-22", TranscriptStatus: "none", UpdatedAt: 1},
		{ID: id, Kind: "good_thing", Date: "2026-02-30", TranscriptStatus: "none", UpdatedAt: 1},
		{ID: id, Kind: "journal", Date: "2026-12-22", TranscriptStatus: "unknown", UpdatedAt: 1},
		{ID: id, Kind: "journal", Date: "2026-12-22", Text: string(make([]rune, 20001)), TranscriptStatus: "none", UpdatedAt: 1},
	}
	for i, bc := range badCases {
		if err := (&SyncRequest{Device: "phone", JournalEntries: []JournalEntry{bc}}).Validate(); err == nil {
			t.Errorf("case %d expected validation error, got nil", i)
		}
	}
}

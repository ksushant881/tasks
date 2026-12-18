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

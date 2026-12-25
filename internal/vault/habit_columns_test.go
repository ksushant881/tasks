package vault

import (
	"encoding/json"
	"os"
	"testing"
)

// The Google Sheet script (sheets/Code.test.js) checks the same file, so a habit
// gets the same id and kind from a vault and from a sheet.
func TestHabitColumnRulesShared(t *testing.T) {
	raw, err := os.ReadFile("testdata/habit_columns.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases []struct{ Name, ID, Kind string }
	if err := json.Unmarshal(raw, &cases); err != nil {
		t.Fatal(err)
	}
	for _, c := range cases {
		table, err := ParseHabitTable("## Log\n| Date | " + c.Name + " | Notes |\n| --- | --- | --- |\n")
		if err != nil {
			t.Fatal(err)
		}
		if got := table.Columns[0]; got.ID != c.ID || got.Kind != c.Kind {
			t.Errorf("%q: got %s/%s, want %s/%s", c.Name, got.ID, got.Kind, c.ID, c.Kind)
		}
	}
}

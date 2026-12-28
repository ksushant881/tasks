package main

import (
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

func TestClaudeUsageHabit(t *testing.T) {
	now := time.Date(2026, 12, 28, 15, 37, 0, 0, time.UTC)
	text := "You are using your subscription\n\n" +
		"Current session: 30% used · 1h 23m of 5h · resets Dec 28, 10:30pm (Asia/Kolkata)\n" +
		"Current week (all models): 31% used · day 3 of 7 · resets Jan 2, 2027, 12pm (Asia/Kolkata)\n" +
		"Current week (other): 99% used · resets Jan 1, 2027, 1:00am (Asia/Kolkata)\n"
	h, err := claudeUsageHabit(text, now)
	if err != nil {
		t.Fatal(err)
	}
	if want := "30 1798477200 31 1798871400"; h.Name != want {
		t.Errorf("name = %q, want %q", h.Name, want)
	}
	if h.ID != "claude-usage" || h.Active || h.UpdatedAt != now.UnixMilli() {
		t.Errorf("habit = %+v", h)
	}

	ist := now.In(time.FixedZone("IST", 19800))
	for name, want := range map[string]string{
		"30 0 31 1798871400": "2027-01-02 31",
		"30 0 31 1798828140": "2027-01-02 31", // 23:59 local, a minute early
		"30 0 0 0":           "",
	} {
		got := ""
		for _, e := range claudeWeekEntries(syncmodel.Habit{Name: name}, ist) {
			got = e.Date + " " + e.Value
			if err := (&syncmodel.SyncRequest{Device: "vault", HabitEntries: []syncmodel.HabitEntry{e}}).Validate(); err != nil {
				t.Error(err)
			}
		}
		if got != want {
			t.Errorf("week entry of %q = %q, want %q", name, got, want)
		}
	}

	unused := "Current session: 0% used\nCurrent week (all models): 5% used · resets Dec 30, 9pm (UTC)\n"
	if h, err := claudeUsageHabit(unused, now); err != nil || h.Name != "0 0 5 1798664400" {
		t.Errorf("unused session: %q, %v", h.Name, err)
	}

	for name, bad := range map[string]string{
		"no week":      "Current session: 30% used\n",
		"other text":   "Please log in",
		"other format": strings.Replace(text, "Dec 28, 10:30pm", "28.12. 22:30", 1),
		"no zone":      "Current session: 1% used · resets soon\nCurrent week (all models): 1% used\n",
	} {
		if h, err := claudeUsageHabit(bad, now); err == nil {
			t.Errorf("%s: got %q, want an error", name, h.Name)
		}
	}
}

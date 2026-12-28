package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"regexp"
	"strconv"
	"strings"
	"time"
	_ "time/tzdata" // Windows has no zone database.

	"github.com/ksushant881/tasks/internal/syncmodel"
)

const (
	claudeUsageHabitID = "claude-usage"
	claudeWeekHabitID  = "claude-week"
)

var (
	claudeLimitRegex = regexp.MustCompile(`(?m)^Current (session|week \(all models\)): (\d{1,3})% used(.*)$`)
	claudeResetRegex = regexp.MustCompile(`resets (.+?) \(([^)]+)\)`)
)

// claudeUsageText asks the Claude Code CLI for the plan limits. It makes no
// model request, so it uses nothing of them.
func claudeUsageText() (string, error) {
	exe, err := exec.LookPath("claude")
	if err != nil {
		return "", err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, exe, "-p", "/usage", "--no-session-persistence")
	cmd.Dir = os.TempDir()
	cmd.WaitDelay = 5 * time.Second
	hideConsole(cmd)
	out, err := cmd.Output()
	return string(out), err
}

// claudeUsageHabit packs the 5-hour and weekly limits into the name of an
// inactive habit: "<used %> <reset, unix s> <used %> <reset, unix s>". The app
// hides inactive habits and reads this one by its id.
// shortcut: a habit row carries the limits so the server needs no change; give them their own table if more such values come.
func claudeUsageHabit(text string, now time.Time) (syncmodel.Habit, error) {
	limits := map[string]string{}
	for _, m := range claudeLimitRegex.FindAllStringSubmatch(text, -1) {
		reset, err := claudeReset(m[3], now)
		if err != nil {
			return syncmodel.Habit{}, err
		}
		limits[m[1]] = m[2] + " " + strconv.FormatInt(reset, 10)
	}
	session, week := limits["session"], limits["week (all models)"]
	if session == "" || week == "" {
		return syncmodel.Habit{}, fmt.Errorf("no 5-hour and weekly limit in the output")
	}
	return syncmodel.Habit{
		ID:           claudeUsageHabitID,
		Name:         session + " " + week,
		Kind:         "check",
		SkipWeekdays: []string{},
		UpdatedAt:    now.UnixMilli(),
	}, nil
}

// claudeWeekEntries keeps the percent used of the week under the date of its
// reset. Every sync overwrites it, so the last value before the reset stays as
// the result of that week. Empty when the week has not started.
func claudeWeekEntries(usage syncmodel.Habit, now time.Time) []syncmodel.HabitEntry {
	n := strings.Fields(usage.Name)
	reset, err := strconv.ParseInt(n[3], 10, 64)
	if err != nil || reset == 0 {
		return nil
	}
	return []syncmodel.HabitEntry{{
		// Rounded: the same reset can be read a minute earlier or later.
		Date:      time.Unix(reset, 0).Round(10 * time.Minute).In(now.Location()).Format("2006-01-02"),
		HabitID:   claudeWeekHabitID,
		Value:     n[2],
		UpdatedAt: now.UnixMilli(),
	}}
}

// claudeReset reads "resets Dec 28, 10:30pm (Asia/Kolkata)"; 0 when a limit has
// no reset time because it is unused.
func claudeReset(s string, now time.Time) (int64, error) {
	m := claudeResetRegex.FindStringSubmatch(s)
	if m == nil {
		if strings.Contains(s, "resets") {
			return 0, fmt.Errorf("unknown reset time %q", s)
		}
		return 0, nil
	}
	loc, err := time.LoadLocation(m[2])
	if err != nil {
		return 0, err
	}
	for _, layout := range []string{"Jan 2, 2006, 3:04pm", "Jan 2, 2006, 3pm"} {
		if t, err := time.ParseInLocation(layout, m[1], loc); err == nil {
			return t.Unix(), nil
		}
	}
	// This year is left out.
	year := now.In(loc).Format("2006 ")
	for _, layout := range []string{"2006 Jan 2, 3:04pm", "2006 Jan 2, 3pm"} {
		if t, err := time.ParseInLocation(layout, year+m[1], loc); err == nil {
			return t.Unix(), nil
		}
	}
	return 0, fmt.Errorf("unknown reset time %q", m[1])
}

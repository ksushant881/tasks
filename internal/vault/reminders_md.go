package vault

import (
	"fmt"
	"sort"
	"strings"
	"time"

	"github.com/ksushant881/tasks/internal/syncmodel"
)

// RenderRemindersMarkdown renders Planning/Reminders.md deterministically.
func RenderRemindersMarkdown(reminders []syncmodel.Reminder, now time.Time) string {
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location())
	todayStr := today.Format("2006-01-02")
	next30Str := today.AddDate(0, 0, 30).Format("2006-01-02")
	doneCutoffMs := now.Add(-7 * 24 * time.Hour).UnixMilli()

	var overdue, todayList, noDate, next30, later, someday, done []syncmodel.Reminder

	for _, r := range reminders {
		if r.Deleted {
			continue
		}
		if r.CompletedAt != nil {
			if *r.CompletedAt >= doneCutoffMs {
				done = append(done, r)
			}
			continue
		}
		if r.DueDate == nil || *r.DueDate == "" {
			if r.Someday {
				someday = append(someday, r)
			} else {
				noDate = append(noDate, r)
			}
		} else if *r.DueDate < todayStr {
			overdue = append(overdue, r)
		} else if *r.DueDate == todayStr {
			todayList = append(todayList, r)
		} else if *r.DueDate <= next30Str {
			next30 = append(next30, r)
		} else {
			later = append(later, r)
		}
	}

	sortOpen := func(list []syncmodel.Reminder) {
		sort.Slice(list, func(i, j int) bool {
			di := ""
			if list[i].DueDate != nil {
				di = *list[i].DueDate
			}
			dj := ""
			if list[j].DueDate != nil {
				dj = *list[j].DueDate
			}
			if di != dj {
				return di < dj
			}
			return list[i].Title < list[j].Title
		})
	}
	sortOpen(overdue)
	sortOpen(todayList)
	sortOpen(noDate)
	sortOpen(next30)
	sortOpen(later)
	sortOpen(someday)
	sort.Slice(done, func(i, j int) bool {
		return *done[i].CompletedAt > *done[j].CompletedAt
	})

	var b strings.Builder
	b.WriteString("# Reminders\n\n")
	b.WriteString("_Generated from Tasks. Edit on the phone or via `tasks-vault add`._\n\n")

	writeSection := func(heading string, items []syncmodel.Reminder, checked bool) {
		b.WriteString("## " + heading + "\n\n")
		if len(items) == 0 {
			b.WriteString("_None_\n\n")
			return
		}
		box := "[ ]"
		if checked {
			box = "[x]"
		}
		for _, r := range items {
			title := sanitizeTitle(r.Title)
			meta := formatMeta(r)
			if meta != "" {
				fmt.Fprintf(&b, "- %s %s (%s)\n", box, title, meta)
			} else {
				fmt.Fprintf(&b, "- %s %s\n", box, title)
			}
		}
		b.WriteString("\n")
	}

	writeSection("Overdue", overdue, false)
	writeSection("Today", todayList, false)
	writeSection("No date", noDate, false)
	writeSection("Next 30 days", next30, false)
	writeSection("Later", later, false)
	writeSection("Someday", someday, false)
	writeSection("Done (last 7 days)", done, true)

	return b.String()
}

func sanitizeTitle(s string) string {
	s = strings.ReplaceAll(s, "[[", "")
	s = strings.ReplaceAll(s, "]]", "")
	return s
}

func formatMeta(r syncmodel.Reminder) string {
	var parts []string
	if r.DueDate != nil && *r.DueDate != "" {
		if dt, err := time.Parse("2006-01-02", *r.DueDate); err == nil {
			parts = append(parts, fmt.Sprintf("%s (%s)", *r.DueDate, dt.Format("Mon")))
		} else {
			parts = append(parts, *r.DueDate)
		}
	}
	if r.RemindTime != nil && *r.RemindTime != "" {
		parts = append(parts, *r.RemindTime)
	}
	return strings.Join(parts, " ")
}

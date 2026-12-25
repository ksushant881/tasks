package syncmodel

// Reminder represents a task item synced between clients and the server.
type Reminder struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Notes       string  `json:"notes"`
	DueDate     *string `json:"due_date"`
	RemindTime  *string `json:"remind_time"`
	CompletedAt *int64  `json:"completed_at"`
	Someday     bool    `json:"someday"`
	Deleted     bool    `json:"deleted"`
	UpdatedAt   int64   `json:"updated_at"`
	Rev         int64   `json:"rev"`
}

// Habit represents a daily habit definition owned by the vault or sheet client.
type Habit struct {
	ID           string   `json:"id"`
	Name         string   `json:"name"`
	Kind         string   `json:"kind"`
	Position     int      `json:"position"`
	SkipWeekdays []string `json:"skip_weekdays"`
	Active       bool     `json:"active"`
	UpdatedAt    int64    `json:"updated_at"`
	Rev          int64    `json:"rev"`
}

// HabitEntry represents a single day's recorded value for a habit.
type HabitEntry struct {
	Date      string `json:"date"`
	HabitID   string `json:"habit_id"`
	Value     string `json:"value"`
	UpdatedAt int64  `json:"updated_at"`
	Rev       int64  `json:"rev"`
}

// JournalEntry represents a daily voice/text journal or good-thing entry.
type JournalEntry struct {
	ID               string  `json:"id"`
	Kind             string  `json:"kind"`
	Date             string  `json:"date"`
	CreatedAt        int64   `json:"created_at"`
	Text             string  `json:"text"`
	AudioID          *string `json:"audio_id"`
	AudioSeconds     *int    `json:"audio_seconds"`
	TranscriptStatus string  `json:"transcript_status"`
	Deleted          bool    `json:"deleted"`
	UpdatedAt        int64   `json:"updated_at"`
	Rev              int64   `json:"rev"`
}

// SyncRequest is the payload sent to POST /api/v1/sync.
type SyncRequest struct {
	Since          int64          `json:"since"`
	Device         string         `json:"device"`
	Reminders      []Reminder     `json:"reminders"`
	Habits         []Habit        `json:"habits"`
	HabitEntries   []HabitEntry   `json:"habit_entries"`
	JournalEntries []JournalEntry `json:"journal_entries"`
}

// SyncResponse is returned by POST /api/v1/sync.
type SyncResponse struct {
	Cursor         int64          `json:"cursor"`
	FullResync     bool           `json:"full_resync,omitempty"`
	Reminders      []Reminder     `json:"reminders"`
	Habits         []Habit        `json:"habits"`
	HabitEntries   []HabitEntry   `json:"habit_entries"`
	JournalEntries []JournalEntry `json:"journal_entries"`
}

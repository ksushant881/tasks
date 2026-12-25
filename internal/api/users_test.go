package api

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"github.com/ksushant881/tasks/internal/auth"
	"github.com/ksushant881/tasks/internal/store"
	"github.com/ksushant881/tasks/internal/syncmodel"
)

const sharedID = "11111111-1111-4111-8111-111111111111"

// newUsersServer returns a server and one token for each device.
func newUsersServer(t *testing.T, devices ...string) (http.Handler, map[string]string) {
	t.Helper()
	st, err := store.Open(filepath.Join(t.TempDir(), "users.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	tokens := map[string]string{}
	var lines []string
	for _, d := range devices {
		tok, line, err := auth.GenerateToken(d)
		if err != nil {
			t.Fatal(err)
		}
		tokens[d] = tok
		lines = append(lines, line)
	}
	v, err := auth.ParseTokenHashes(strings.Join(lines, ","))
	if err != nil {
		t.Fatal(err)
	}
	return NewServerWithAudioDir(st, v, slog.New(slog.NewJSONHandler(io.Discard, nil)), t.TempDir()).Handler(), tokens
}

func syncAs(t *testing.T, h http.Handler, token string, req syncmodel.SyncRequest, wantCode int) syncmodel.SyncResponse {
	t.Helper()
	body, _ := json.Marshal(req)
	rec := doSyncReq(t, h, token, body)
	if rec.Code != wantCode {
		t.Fatalf("got %d, want %d: %s", rec.Code, wantCode, rec.Body)
	}
	var resp syncmodel.SyncResponse
	if rec.Code == http.StatusOK {
		if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
			t.Fatal(err)
		}
	}
	return resp
}

func audioAs(h http.Handler, token, method, body string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, "/api/v1/audio/"+sharedID, strings.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestSheetRole(t *testing.T) {
	h, tok := newUsersServer(t, "u2/phone", "u2/sheet")
	habit := []syncmodel.Habit{{ID: "swim", Name: "Swim", Kind: "check", Active: true, UpdatedAt: 1}}
	reminder := []syncmodel.Reminder{{ID: sharedID, Title: "Buy milk", UpdatedAt: 1}}
	entry := []syncmodel.HabitEntry{{Date: "2026-12-18", HabitID: "swim", Value: "x", UpdatedAt: 1}}
	journal := []syncmodel.JournalEntry{{ID: sharedID, Kind: "journal", Date: "2026-12-18", CreatedAt: 1, Text: "Sun", TranscriptStatus: "none", UpdatedAt: 1}}

	syncAs(t, h, tok["u2/phone"], syncmodel.SyncRequest{Device: "phone", Habits: habit}, http.StatusForbidden)
	syncAs(t, h, tok["u2/phone"], syncmodel.SyncRequest{Device: "phone", Reminders: reminder, HabitEntries: entry, JournalEntries: journal}, http.StatusOK)
	for name, req := range map[string]syncmodel.SyncRequest{
		"reminders": {Device: "sheet", Habits: habit, Reminders: reminder},
		"entries":   {Device: "sheet", HabitEntries: entry},
		"journal":   {Device: "sheet", JournalEntries: journal},
	} {
		t.Run(name, func(t *testing.T) { syncAs(t, h, tok["u2/sheet"], req, http.StatusForbidden) })
	}

	resp := syncAs(t, h, tok["u2/sheet"], syncmodel.SyncRequest{Device: "sheet", Habits: habit}, http.StatusOK)
	if len(resp.Habits) != 1 || len(resp.HabitEntries) != 1 {
		t.Fatalf("sheet must get habits and entries, got %+v", resp)
	}
	if resp.Reminders == nil || len(resp.Reminders) != 0 || resp.JournalEntries == nil || len(resp.JournalEntries) != 0 {
		t.Fatalf("sheet must get empty reminders and journal lists, got %+v", resp)
	}
	for _, method := range []string{http.MethodPut, http.MethodGet, http.MethodDelete} {
		if rec := audioAs(h, tok["u2/sheet"], method, "x"); rec.Code != http.StatusForbidden {
			t.Fatalf("sheet %s audio: got %d", method, rec.Code)
		}
	}
}

func TestTokenDecidesTheUser(t *testing.T) {
	h, tok := newUsersServer(t, "phone", "vault", "u1/phone-iphone", "u2/phone", "u2/vault")
	reminder := func(title string) syncmodel.SyncRequest {
		return syncmodel.SyncRequest{Device: "phone", Reminders: []syncmodel.Reminder{{ID: sharedID, Title: title, UpdatedAt: 1}}}
	}
	syncAs(t, h, tok["phone"], reminder("a"), http.StatusOK)
	syncAs(t, h, tok["u2/phone"], reminder("b"), http.StatusOK)
	for device, want := range map[string]string{"phone": "a", "vault": "a", "u1/phone-iphone": "a", "u2/phone": "b", "u2/vault": "b"} {
		// The device name in the body must not matter.
		resp := syncAs(t, h, tok[device], syncmodel.SyncRequest{Device: "u1/phone"}, http.StatusOK)
		if len(resp.Reminders) != 1 || resp.Reminders[0].Title != want {
			t.Errorf("%s: got %+v, want %q", device, resp.Reminders, want)
		}
	}
}

func TestAudioPerUser(t *testing.T) {
	h, tok := newUsersServer(t, "phone", "vault", "u2/phone", "u2/vault", "u3/phone")
	expect := func(device, method, body string, code int, want string) {
		t.Helper()
		rec := audioAs(h, tok[device], method, body)
		if rec.Code != code || (want != "" && rec.Body.String() != want) {
			t.Fatalf("%s %s: got %d %q, want %d %q", device, method, rec.Code, rec.Body, code, want)
		}
	}
	expect("phone", http.MethodPut, "from-u1", http.StatusOK, "")
	expect("u2/vault", http.MethodGet, "", http.StatusNotFound, "")
	expect("u2/vault", http.MethodDelete, "", http.StatusOK, "")
	expect("vault", http.MethodGet, "", http.StatusOK, "from-u1")
	expect("u2/phone", http.MethodPut, "from-u2", http.StatusOK, "")
	expect("u2/vault", http.MethodGet, "", http.StatusOK, "from-u2")
	expect("vault", http.MethodGet, "", http.StatusOK, "from-u1")
	// Nobody would transcribe it.
	expect("u3/phone", http.MethodPut, "from-u3", http.StatusForbidden, "")
}

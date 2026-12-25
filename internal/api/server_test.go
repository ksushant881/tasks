package api

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/ksushant881/tasks/internal/auth"
	"github.com/ksushant881/tasks/internal/store"
	"github.com/ksushant881/tasks/internal/syncmodel"
)

type testEnv struct {
	srv        *Server
	store      *store.Store
	phoneToken string
	vaultToken string
}

func newTestEnv(t *testing.T) *testEnv {
	t.Helper()
	st, err := store.Open(filepath.Join(t.TempDir(), "api.db"))
	if err != nil {
		t.Fatalf("store.Open: %v", err)
	}
	t.Cleanup(func() { _ = st.Close() })

	phoneTok, phoneLine, err := auth.GenerateToken("phone")
	if err != nil {
		t.Fatalf("GenerateToken phone: %v", err)
	}
	vaultTok, vaultLine, err := auth.GenerateToken("vault")
	if err != nil {
		t.Fatalf("GenerateToken vault: %v", err)
	}

	verifier, err := auth.ParseTokenHashes(phoneLine + "," + vaultLine)
	if err != nil {
		t.Fatalf("ParseTokenHashes: %v", err)
	}

	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	srv := NewServerWithAudioDir(st, verifier, logger, t.TempDir())
	return &testEnv{
		srv:        srv,
		store:      st,
		phoneToken: phoneTok,
		vaultToken: vaultTok,
	}
}

func doSyncReq(t *testing.T, h http.Handler, token string, body []byte) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/sync", bytes.NewReader(body))
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestHealthz(t *testing.T) {
	env := newTestEnv(t)
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	rec := httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", rec.Code)
	}
	if !strings.Contains(rec.Body.String(), `"ok"`) {
		t.Fatalf("unexpected body: %s", rec.Body.String())
	}
	if rec.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Fatalf("missing security header")
	}
	if rec.Header().Get("Access-Control-Allow-Origin") != "" {
		t.Fatalf("unexpected CORS header")
	}
}

func TestSyncAuthAndHabitsPermission(t *testing.T) {
	env := newTestEnv(t)
	h := env.srv.Handler()

	// Wrong token -> 401
	rec := doSyncReq(t, h, "bad-token", []byte(`{"since":0,"device":"phone"}`))
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", rec.Code)
	}

	// Phone sending habits -> 403
	habitPayload, _ := json.Marshal(syncmodel.SyncRequest{
		Since:  0,
		Device: "phone",
		Habits: []syncmodel.Habit{{
			ID: "gym", Name: "Gym", Kind: "check", Position: 0, Active: true, UpdatedAt: 1000,
		}},
	})
	rec = doSyncReq(t, h, env.phoneToken, habitPayload)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for phone habits, got %d: %s", rec.Code, rec.Body.String())
	}

	// Vault sending habits -> 200
	rec = doSyncReq(t, h, env.vaultToken, habitPayload)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 for vault habits, got %d: %s", rec.Code, rec.Body.String())
	}
}

func TestSyncValidationLimits(t *testing.T) {
	env := newTestEnv(t)
	h := env.srv.Handler()

	// 1. Body over 1 MiB -> 400
	huge := append([]byte(`{"since":0,"device":"phone","reminders":[],"notes":"`), bytes.Repeat([]byte("a"), 1<<20)...)
	huge = append(huge, []byte(`"}`)...)
	rec := doSyncReq(t, h, env.phoneToken, huge)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for >1MiB body, got %d", rec.Code)
	}

	// 2. 1001 rows -> 400
	many := make([]syncmodel.HabitEntry, 1001)
	for i := range many {
		many[i] = syncmodel.HabitEntry{Date: "2026-12-18", HabitID: "gym", Value: "x", UpdatedAt: 1000}
	}
	payload1001, _ := json.Marshal(syncmodel.SyncRequest{Device: "phone", HabitEntries: many})
	rec = doSyncReq(t, h, env.phoneToken, payload1001)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for 1001 rows, got %d", rec.Code)
	}

	// 3. 501-char title -> 400
	longTitle := strings.Repeat("a", 501)
	pLong, _ := json.Marshal(syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: "11111111-1111-4111-8111-111111111111", Title: longTitle, UpdatedAt: 1000,
		}},
	})
	rec = doSyncReq(t, h, env.phoneToken, pLong)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for 501-char title, got %d", rec.Code)
	}

	// 4. Bad date 2026-02-30 -> 400
	badDate := "2026-02-30"
	pDate, _ := json.Marshal(syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: "11111111-1111-4111-8111-111111111111", Title: "Bad date", DueDate: &badDate, UpdatedAt: 1000,
		}},
	})
	rec = doSyncReq(t, h, env.phoneToken, pDate)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for bad date, got %d", rec.Code)
	}

	// 5. Bad time 24:00 -> 400
	badTime := "24:00"
	pTime, _ := json.Marshal(syncmodel.SyncRequest{
		Device: "phone",
		Reminders: []syncmodel.Reminder{{
			ID: "11111111-1111-4111-8111-111111111111", Title: "Bad time", RemindTime: &badTime, UpdatedAt: 1000,
		}},
	})
	rec = doSyncReq(t, h, env.phoneToken, pTime)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for bad time, got %d", rec.Code)
	}

	// Confirm nothing was applied.
	checkRec := doSyncReq(t, h, env.phoneToken, []byte(`{"since":0,"device":"phone"}`))
	if checkRec.Code != http.StatusOK {
		t.Fatalf("check sync failed: %d", checkRec.Code)
	}
	var resp syncmodel.SyncResponse
	if err := json.Unmarshal(checkRec.Body.Bytes(), &resp); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	if resp.Cursor != 0 || len(resp.Reminders) != 0 || len(resp.HabitEntries) != 0 {
		t.Fatalf("invalid requests should apply nothing, got %+v", resp)
	}
}

type panicStore struct{}

func (panicStore) Ping(context.Context) error { return nil }
func (panicStore) Sync(context.Context, string, syncmodel.SyncRequest, time.Time) (syncmodel.SyncResponse, error) {
	panic("boom")
}

func TestPanicRecovery(t *testing.T) {
	tok, line, _ := auth.GenerateToken("phone")
	v, _ := auth.ParseTokenHashes(line)
	srv := NewServer(panicStore{}, v, slog.New(slog.NewJSONHandler(io.Discard, nil)))

	rec := doSyncReq(t, srv.Handler(), tok, []byte(`{"since":0,"device":"phone"}`))
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("expected 500, got %d", rec.Code)
	}
	if strings.Contains(rec.Body.String(), "goroutine") || strings.Contains(rec.Body.String(), "boom") {
		t.Fatalf("stack trace leaked in response: %s", rec.Body.String())
	}
}

func TestStartupRefusesMissingTokenHashes(t *testing.T) {
	cmd := exec.Command("go", "run", "../../cmd/tasksd")
	cmd.Env = append(cmd.Environ(), "TOKEN_HASHES=", "DATABASE_PATH="+filepath.Join(t.TempDir(), "s.db"))
	out, err := cmd.CombinedOutput()
	if err == nil {
		t.Fatalf("expected non-zero exit when TOKEN_HASHES is missing, output: %s", out)
	}
}

func TestRequestLogIncludesDeviceAndNeverToken(t *testing.T) {
	st, err := store.Open(filepath.Join(t.TempDir(), "log.db"))
	if err != nil {
		t.Fatalf("store.Open: %v", err)
	}
	defer func() { _ = st.Close() }()

	phoneTok, phoneLine, err := auth.GenerateToken("phone")
	if err != nil {
		t.Fatalf("GenerateToken: %v", err)
	}
	verifier, err := auth.ParseTokenHashes(phoneLine)
	if err != nil {
		t.Fatalf("ParseTokenHashes: %v", err)
	}

	var logBuf bytes.Buffer
	logger := slog.New(slog.NewJSONHandler(&logBuf, nil))
	srv := NewServerWithAudioDir(st, verifier, logger, t.TempDir())

	rec := doSyncReq(t, srv.Handler(), phoneTok, []byte(`{"since":0,"device":"phone"}`))
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", rec.Code)
	}

	logLine := logBuf.String()
	if !strings.Contains(logLine, `"device":"u1/phone"`) {
		t.Fatalf("expected log line to contain device phone, got: %s", logLine)
	}
	if strings.Contains(logLine, phoneTok) {
		t.Fatalf("token leaked in log line: %s", logLine)
	}
}

func TestRecoverMiddlewareAbortAndPartialWrite(t *testing.T) {
	env := newTestEnv(t)

	// 1. http.ErrAbortHandler must be re-panicked.
	abortHandler := env.srv.recoverMiddleware(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {
		panic(http.ErrAbortHandler)
	}))
	func() {
		defer func() {
			r := recover()
			if r != http.ErrAbortHandler {
				t.Fatalf("expected http.ErrAbortHandler re-panic, got %v", r)
			}
		}()
		abortHandler.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, "/", nil))
	}()

	// 2. Panic after response headers/body written must not overwrite with 500 JSON.
	partialHandler := env.srv.recoverMiddleware(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("partial"))
		panic("late panic")
	}))
	rec := httptest.NewRecorder()
	partialHandler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 preserved, got %d", rec.Code)
	}
	if rec.Body.String() != "partial" {
		t.Fatalf("expected partial body without 500 JSON, got %q", rec.Body.String())
	}
}

func TestAudioEndpointsAuthLimitsAndIdempotency(t *testing.T) {
	env := newTestEnv(t)
	audioID := "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
	payload := []byte("fake-m4a-audio-bytes")

	// 1. Invalid UUID -> 400
	req := httptest.NewRequest(http.MethodPut, "/api/v1/audio/not-a-uuid", bytes.NewReader(payload))
	req.Header.Set("Authorization", "Bearer "+env.phoneToken)
	rec := httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid uuid, got %d", rec.Code)
	}

	// 2. Vault cannot PUT audio -> 403
	req = httptest.NewRequest(http.MethodPut, "/api/v1/audio/"+audioID, bytes.NewReader(payload))
	req.Header.Set("Authorization", "Bearer "+env.vaultToken)
	rec = httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for vault PUT, got %d", rec.Code)
	}

	// 3. Phone PUT audio -> 200 (and idempotent second PUT -> 200)
	for i := 0; i < 2; i++ {
		req = httptest.NewRequest(http.MethodPut, "/api/v1/audio/"+audioID, bytes.NewReader(payload))
		req.Header.Set("Authorization", "Bearer "+env.phoneToken)
		rec = httptest.NewRecorder()
		env.srv.Handler().ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("PUT attempt %d expected 200, got %d (%s)", i, rec.Code, rec.Body.String())
		}
	}

	// 4. Phone cannot GET or DELETE audio -> 403
	for _, method := range []string{http.MethodGet, http.MethodDelete} {
		req = httptest.NewRequest(method, "/api/v1/audio/"+audioID, nil)
		req.Header.Set("Authorization", "Bearer "+env.phoneToken)
		rec = httptest.NewRecorder()
		env.srv.Handler().ServeHTTP(rec, req)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403 for phone %s, got %d", method, rec.Code)
		}
	}

	// 5. Vault GET streams exact bytes -> 200
	req = httptest.NewRequest(http.MethodGet, "/api/v1/audio/"+audioID, nil)
	req.Header.Set("Authorization", "Bearer "+env.vaultToken)
	rec = httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusOK || !bytes.Equal(rec.Body.Bytes(), payload) {
		t.Fatalf("GET expected 200 with payload, got %d (%q)", rec.Code, rec.Body.String())
	}

	// 6. Vault DELETE removes file -> 200, subsequent GET -> 404
	req = httptest.NewRequest(http.MethodDelete, "/api/v1/audio/"+audioID, nil)
	req.Header.Set("Authorization", "Bearer "+env.vaultToken)
	rec = httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE expected 200, got %d", rec.Code)
	}

	req = httptest.NewRequest(http.MethodGet, "/api/v1/audio/"+audioID, nil)
	req.Header.Set("Authorization", "Bearer "+env.vaultToken)
	rec = httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("GET after DELETE expected 404, got %d", rec.Code)
	}

	// 7. Over 10 MiB body rejected with 413
	oversized := bytes.NewReader(make([]byte, (10<<20)+1))
	req = httptest.NewRequest(http.MethodPut, "/api/v1/audio/"+audioID, oversized)
	req.Header.Set("Authorization", "Bearer "+env.phoneToken)
	rec = httptest.NewRecorder()
	env.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("expected 413 for >10 MiB audio, got %d", rec.Code)
	}
}

// trickleBody writes n chunks of size bytes with a pause between them, so the
// request body takes longer than the server's ReadTimeout to arrive.
func trickleBody(prefix []byte, n, size int, pause time.Duration) io.Reader {
	pr, pw := io.Pipe()
	go func() {
		if len(prefix) > 0 {
			if _, err := pw.Write(prefix); err != nil {
				return
			}
		}
		chunk := bytes.Repeat([]byte{'a'}, size)
		for i := 0; i < n; i++ {
			time.Sleep(pause)
			if _, err := pw.Write(chunk); err != nil {
				return
			}
		}
		_ = pw.Close()
	}()
	return pr
}

func TestAudioUploadOutlivesServerReadTimeoutButSyncDoesNot(t *testing.T) {
	env := newTestEnv(t)
	old := audioTransferTimeout
	audioTransferTimeout = 10 * time.Second
	t.Cleanup(func() { audioTransferTimeout = old })

	ts := httptest.NewUnstartedServer(env.srv.Handler())
	ts.Config.ReadTimeout = 300 * time.Millisecond
	ts.Config.WriteTimeout = 300 * time.Millisecond
	ts.Start()
	t.Cleanup(ts.Close)

	audioID := "dddddddd-dddd-4ddd-8ddd-dddddddddddd"
	req, _ := http.NewRequest(http.MethodPut, ts.URL+"/api/v1/audio/"+audioID, trickleBody(nil, 10, 16<<10, 100*time.Millisecond))
	req.Header.Set("Authorization", "Bearer "+env.phoneToken)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("slow audio upload failed: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("slow audio upload: want 200, got %d", resp.StatusCode)
	}

	syncReq, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/sync",
		trickleBody([]byte(`{"since":0,"device":"phone","pad":"`), 10, 16, 100*time.Millisecond))
	syncReq.Header.Set("Authorization", "Bearer "+env.phoneToken)
	syncResp, err := http.DefaultClient.Do(syncReq)
	if err == nil {
		_ = syncResp.Body.Close()
		if syncResp.StatusCode == http.StatusOK {
			t.Fatalf("slow sync body should hit the server ReadTimeout, got 200")
		}
	}
}

func TestConcurrentAudioUploadsDoNotBlockEachOther(t *testing.T) {
	env := newTestEnv(t)
	h := env.srv.Handler()

	pr, pw := io.Pipe()
	slowDone := make(chan int, 1)
	go func() {
		req := httptest.NewRequest(http.MethodPut, "/api/v1/audio/eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee", pr)
		req.Header.Set("Authorization", "Bearer "+env.phoneToken)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		slowDone <- rec.Code
	}()
	// io.Pipe is synchronous: once this write returns, the slow handler is
	// inside its body copy.
	if _, err := pw.Write([]byte("first-half")); err != nil {
		t.Fatalf("pipe write: %v", err)
	}

	fastDone := make(chan int, 1)
	go func() {
		req := httptest.NewRequest(http.MethodPut, "/api/v1/audio/ffffffff-ffff-4fff-8fff-ffffffffffff", bytes.NewReader([]byte("fast")))
		req.Header.Set("Authorization", "Bearer "+env.phoneToken)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		fastDone <- rec.Code
	}()

	select {
	case code := <-fastDone:
		if code != http.StatusOK {
			t.Fatalf("fast upload: want 200, got %d", code)
		}
	case <-time.After(2 * time.Second):
		_ = pw.Close()
		t.Fatalf("fast upload blocked behind an in-progress upload")
	}

	_, _ = pw.Write([]byte("second-half"))
	_ = pw.Close()
	if code := <-slowDone; code != http.StatusOK {
		t.Fatalf("slow upload: want 200, got %d", code)
	}
}

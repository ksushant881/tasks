package api

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/ksushant881/tasks/internal/auth"
	"github.com/ksushant881/tasks/internal/syncmodel"
)

const (
	maxBodyBytes     = 1 << 20   // 1 MiB
	maxAudioBytes    = 10 << 20  // 10 MiB
	maxAudioDirBytes = 500 << 20 // 500 MiB per user
)

// audioTransferTimeout replaces the server-wide read and write timeouts for
// audio uploads and downloads, which can take minutes on a mobile connection.
var audioTransferTimeout = 5 * time.Minute

type apiCtxKey int

const deviceHolderKey apiCtxKey = 1

type deviceHolder struct {
	identity auth.Identity
}

// SyncStore defines the persistence operations required by the HTTP handlers.
type SyncStore interface {
	Ping(ctx context.Context) error
	Sync(ctx context.Context, user string, req syncmodel.SyncRequest, now time.Time) (syncmodel.SyncResponse, error)
}

// Server wraps the HTTP router, store, auth verifier, and logger.
type Server struct {
	store    SyncStore
	verifier *auth.Verifier
	logger   *slog.Logger
	audioDir string
	audioMu  sync.Mutex
	nowFunc  func() time.Time
	handler  http.Handler
}

// NewServer constructs an HTTP handler with security headers, logging, panic recovery, and routes.
func NewServer(store SyncStore, verifier *auth.Verifier, logger *slog.Logger) *Server {
	return NewServerWithAudioDir(store, verifier, logger, filepath.Join(os.TempDir(), "tasks-audio"))
}

// NewServerWithAudioDir constructs an HTTP handler with a configured audio storage directory.
func NewServerWithAudioDir(store SyncStore, verifier *auth.Verifier, logger *slog.Logger, audioDir string) *Server {
	s := &Server{
		store:    store,
		verifier: verifier,
		logger:   logger,
		audioDir: audioDir,
		nowFunc:  time.Now,
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", s.handleHealthz)
	mux.Handle("POST /api/v1/sync", s.requireAuth(http.HandlerFunc(s.handleSync)))
	mux.Handle("PUT /api/v1/audio/{audio_id}", s.requireAuth(http.HandlerFunc(s.handleAudioPut)))
	mux.Handle("GET /api/v1/audio/{audio_id}", s.requireAuth(http.HandlerFunc(s.handleAudioGet)))
	mux.Handle("DELETE /api/v1/audio/{audio_id}", s.requireAuth(http.HandlerFunc(s.handleAudioDelete)))

	s.handler = s.recoverMiddleware(s.logMiddleware(s.securityHeaders(mux)))
	return s
}

// Handler returns the root http.Handler.
func (s *Server) Handler() http.Handler {
	return s.handler
}

func (s *Server) handleHealthz(w http.ResponseWriter, r *http.Request) {
	if err := s.store.Ping(r.Context()); err != nil {
		writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "database unavailable"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (s *Server) handleSync(w http.ResponseWriter, r *http.Request) {
	id, _ := auth.IdentityFromContext(r.Context())

	r.Body = http.MaxBytesReader(w, r.Body, maxBodyBytes)
	var req syncmodel.SyncRequest
	dec := json.NewDecoder(r.Body)
	if err := dec.Decode(&req); err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			writeJSON(w, http.StatusBadRequest, map[string]string{"error": "request body exceeds 1 MiB"})
			return
		}
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid JSON payload"})
		return
	}
	if err := dec.Decode(&struct{}{}); err != io.EOF {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "unexpected trailing JSON data"})
		return
	}

	if err := req.Validate(); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": err.Error()})
		return
	}

	if len(req.Habits) > 0 && id.Role != auth.RoleVault && id.Role != auth.RoleSheet {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "only a vault or sheet device may modify habits"})
		return
	}
	if id.Role == auth.RoleSheet && len(req.Reminders)+len(req.HabitEntries)+len(req.JournalEntries) > 0 {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "a sheet device may only modify habits"})
		return
	}

	resp, err := s.store.Sync(r.Context(), id.User, req, s.nowFunc())
	if err != nil {
		s.logger.Error("sync failed", slog.String("device", id.String()), slog.String("error", err.Error()))
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "internal server error"})
		return
	}

	if id.Role == auth.RoleSheet {
		resp.Reminders = []syncmodel.Reminder{}
		resp.JournalEntries = []syncmodel.JournalEntry{}
	}

	writeJSON(w, http.StatusOK, resp)
}

func (s *Server) handleAudioPut(w http.ResponseWriter, r *http.Request) {
	id, _ := auth.IdentityFromContext(r.Context())
	if id.Role != auth.RolePhone {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "only phone device may upload audio"})
		return
	}
	if !s.verifier.HasRole(id.User, auth.RoleVault) {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "no vault device to transcribe audio"})
		return
	}
	audioID := r.PathValue("audio_id")
	if !syncmodel.IsValidUUIDv4(audioID) {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid audio_id"})
		return
	}

	extendAudioDeadlines(w)

	audioDir := s.audioDirFor(id.User)
	if err := os.MkdirAll(audioDir, 0o750); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "audio storage unavailable"})
		return
	}
	targetPath := filepath.Join(s.audioDirFor(id.User), audioID+".m4a")

	// The lock covers only the existence and size checks and the final rename,
	// never the body copy, so one slow upload does not block the others.
	s.audioMu.Lock()
	_, statErr := os.Stat(targetPath)
	exists := statErr == nil
	var totalSize int64
	var sizeErr error
	if !exists {
		totalSize, sizeErr = dirSizeBytes(audioDir)
	}
	s.audioMu.Unlock()

	if exists {
		// Idempotent: already uploaded.
		if _, err := io.Copy(io.Discard, http.MaxBytesReader(w, r.Body, maxAudioBytes)); err != nil {
			var maxErr *http.MaxBytesError
			if errors.As(err, &maxErr) {
				writeJSON(w, http.StatusRequestEntityTooLarge, map[string]string{"error": "audio exceeds 10 MiB"})
				return
			}
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
		return
	}
	if sizeErr != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "audio storage unavailable"})
		return
	}
	if totalSize >= maxAudioDirBytes {
		writeJSON(w, http.StatusInsufficientStorage, map[string]string{"error": "audio storage cap reached"})
		return
	}

	tmp, err := os.CreateTemp(audioDir, ".upload-*.tmp")
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "audio storage unavailable"})
		return
	}
	tmpName := tmp.Name()
	cleanup := true
	defer func() {
		_ = tmp.Close()
		if cleanup {
			_ = os.Remove(tmpName)
		}
	}()

	r.Body = http.MaxBytesReader(w, r.Body, maxAudioBytes)
	if _, err := io.Copy(tmp, r.Body); err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			writeJSON(w, http.StatusRequestEntityTooLarge, map[string]string{"error": "audio exceeds 10 MiB"})
			return
		}
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "failed reading audio body"})
		return
	}
	if err := tmp.Close(); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "failed saving audio"})
		return
	}

	s.audioMu.Lock()
	defer s.audioMu.Unlock()
	if _, err := os.Stat(targetPath); err == nil {
		// A parallel upload of the same id finished first; keep that one.
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
		return
	}
	if err := os.Rename(tmpName, targetPath); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "failed saving audio"})
		return
	}
	cleanup = false
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

// audioDirFor returns the folder of one user's recordings. DefaultUser keeps the
// top folder, where recordings from before users existed are.
func (s *Server) audioDirFor(user string) string {
	if user == auth.DefaultUser {
		return s.audioDir
	}
	return filepath.Join(s.audioDir, user)
}

// extendAudioDeadlines lifts the server-wide read and write timeouts for one
// audio request. Errors are ignored: test recorders do not support deadlines.
func extendAudioDeadlines(w http.ResponseWriter) {
	rc := http.NewResponseController(w)
	deadline := time.Now().Add(audioTransferTimeout)
	_ = rc.SetReadDeadline(deadline)
	_ = rc.SetWriteDeadline(deadline)
}

func (s *Server) handleAudioGet(w http.ResponseWriter, r *http.Request) {
	id, _ := auth.IdentityFromContext(r.Context())
	if id.Role != auth.RoleVault {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "only vault device may download audio"})
		return
	}
	audioID := r.PathValue("audio_id")
	if !syncmodel.IsValidUUIDv4(audioID) {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid audio_id"})
		return
	}
	targetPath := filepath.Join(s.audioDirFor(id.User), audioID+".m4a")
	f, err := os.Open(targetPath)
	if err != nil {
		if os.IsNotExist(err) {
			writeJSON(w, http.StatusNotFound, map[string]string{"error": "audio not found"})
			return
		}
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "audio read failed"})
		return
	}
	defer func() { _ = f.Close() }()

	extendAudioDeadlines(w)
	w.Header().Set("Content-Type", "audio/mp4")
	w.WriteHeader(http.StatusOK)
	_, _ = io.Copy(w, f)
}

func (s *Server) handleAudioDelete(w http.ResponseWriter, r *http.Request) {
	id, _ := auth.IdentityFromContext(r.Context())
	if id.Role != auth.RoleVault {
		writeJSON(w, http.StatusForbidden, map[string]string{"error": "only vault device may delete audio"})
		return
	}
	audioID := r.PathValue("audio_id")
	if !syncmodel.IsValidUUIDv4(audioID) {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid audio_id"})
		return
	}
	targetPath := filepath.Join(s.audioDirFor(id.User), audioID+".m4a")
	if err := os.Remove(targetPath); err != nil && !os.IsNotExist(err) {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "audio delete failed"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func dirSizeBytes(dir string) (int64, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return 0, err
	}
	var total int64
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		info, err := e.Info()
		if err == nil {
			total += info.Size()
		}
	}
	return total, nil
}

func (s *Server) requireAuth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ip := auth.ClientIP(r)
		if s.verifier.IsRateLimited(ip) {
			w.Header().Set("Retry-After", "60")
			writeJSON(w, http.StatusTooManyRequests, map[string]string{"error": "too many failed attempts"})
			return
		}

		header := r.Header.Get("Authorization")
		const prefix = "Bearer "
		if !strings.HasPrefix(header, prefix) {
			s.verifier.RecordFailure(ip)
			writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "unauthorized"})
			return
		}
		token := strings.TrimPrefix(header, prefix)
		id, ok := s.verifier.Authenticate(token)
		if !ok {
			s.verifier.RecordFailure(ip)
			writeJSON(w, http.StatusUnauthorized, map[string]string{"error": "unauthorized"})
			return
		}

		if holder, ok := r.Context().Value(deviceHolderKey).(*deviceHolder); ok && holder != nil {
			holder.identity = id
		}
		ctx := auth.ContextWithIdentity(r.Context(), id)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func (s *Server) securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Content-Security-Policy", "default-src 'none'")
		w.Header().Set("Referrer-Policy", "no-referrer")
		next.ServeHTTP(w, r)
	})
}

type writeTracker struct {
	http.ResponseWriter
	written bool
}

func (wt *writeTracker) WriteHeader(code int) {
	wt.written = true
	wt.ResponseWriter.WriteHeader(code)
}

// Unwrap lets http.NewResponseController reach the underlying connection.
func (wt *writeTracker) Unwrap() http.ResponseWriter { return wt.ResponseWriter }

func (wt *writeTracker) Write(b []byte) (int, error) {
	wt.written = true
	return wt.ResponseWriter.Write(b)
}

func (s *Server) recoverMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		wt := &writeTracker{ResponseWriter: w}
		defer func() {
			if rec := recover(); rec != nil {
				if rec == http.ErrAbortHandler {
					panic(rec)
				}
				s.logger.Error("panic recovered", slog.String("path", r.URL.Path))
				if !wt.written {
					writeJSON(wt, http.StatusInternalServerError, map[string]string{"error": "internal server error"})
				}
			}
		}()
		next.ServeHTTP(wt, r)
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (sr *statusRecorder) WriteHeader(code int) {
	sr.status = code
	sr.ResponseWriter.WriteHeader(code)
}

// Unwrap lets http.NewResponseController reach the underlying connection.
func (sr *statusRecorder) Unwrap() http.ResponseWriter { return sr.ResponseWriter }

func (s *Server) logMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		holder := &deviceHolder{}
		r = r.WithContext(context.WithValue(r.Context(), deviceHolderKey, holder))
		rec := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(rec, r)

		s.logger.Info("http request",
			slog.String("method", r.Method),
			slog.String("path", r.URL.Path),
			slog.Int("status", rec.status),
			slog.Int64("ms", time.Since(start).Milliseconds()),
			slog.String("device", holder.identity.String()),
		)
	})
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

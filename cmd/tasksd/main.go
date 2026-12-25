package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/ksushant881/tasks/internal/api"
	"github.com/ksushant881/tasks/internal/auth"
	"github.com/ksushant881/tasks/internal/store"
)

func main() {
	if len(os.Args) >= 2 && os.Args[1] == "token" {
		if len(os.Args) != 3 {
			fmt.Fprintln(os.Stderr, "usage: tasksd token <user>/<role>[-<label>]   (role: phone, vault or sheet)")
			os.Exit(2)
		}
		token, hashLine, err := auth.GenerateToken(os.Args[2])
		if err != nil {
			fmt.Fprintf(os.Stderr, "error: %v\n", err)
			os.Exit(1)
		}
		fmt.Printf("TOKEN=%s\nTOKEN_HASH=%s\n", token, hashLine)
		return
	}

	logger := newLogger(os.Getenv("LOG_LEVEL"))

	verifier, err := auth.ParseTokenHashes(os.Getenv("TOKEN_HASHES"))
	if err != nil {
		logger.Error("invalid configuration", slog.String("error", err.Error()))
		os.Exit(1)
	}

	dbPath := os.Getenv("DATABASE_PATH")
	if dbPath == "" {
		dbPath = "./tasks.db"
	}
	listenAddr := os.Getenv("LISTEN_ADDR")
	if listenAddr == "" {
		listenAddr = ":8080"
	}

	st, err := store.Open(dbPath)
	if err != nil {
		logger.Error("open database failed", slog.String("error", err.Error()))
		os.Exit(1)
	}
	defer func() { _ = st.Close() }()

	if purged, err := st.PurgeTombstones(context.Background(), time.Now()); err != nil {
		logger.Error("initial tombstone purge failed", slog.String("error", err.Error()))
	} else if purged > 0 {
		logger.Info("purged expired tombstones", slog.Int64("count", purged))
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	go runDailyPurge(ctx, st, logger)

	audioDir := os.Getenv("AUDIO_DIR")
	if audioDir == "" {
		audioDir = filepath.Join(filepath.Dir(dbPath), "audio")
	}
	apiSrv := api.NewServerWithAudioDir(st, verifier, logger, audioDir)
	httpSrv := &http.Server{
		Addr:              listenAddr,
		Handler:           apiSrv.Handler(),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      15 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	errCh := make(chan error, 1)
	go func() {
		logger.Info("server listening", slog.String("addr", listenAddr))
		errCh <- httpSrv.ListenAndServe()
	}()

	select {
	case err := <-errCh:
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			logger.Error("server error", slog.String("error", err.Error()))
			os.Exit(1)
		}
	case <-ctx.Done():
		logger.Info("shutting down")
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if err := httpSrv.Shutdown(shutdownCtx); err != nil {
			logger.Error("graceful shutdown failed", slog.String("error", err.Error()))
		}
	}
}

func runDailyPurge(ctx context.Context, st *store.Store, logger *slog.Logger) {
	ticker := time.NewTicker(24 * time.Hour)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case now := <-ticker.C:
			purged, err := st.PurgeTombstones(ctx, now)
			if err != nil {
				logger.Error("daily tombstone purge failed", slog.String("error", err.Error()))
				continue
			}
			if purged > 0 {
				logger.Info("purged expired tombstones", slog.Int64("count", purged))
			}
		}
	}
}

func newLogger(levelStr string) *slog.Logger {
	level := slog.LevelInfo
	switch strings.ToLower(strings.TrimSpace(levelStr)) {
	case "debug":
		level = slog.LevelDebug
	case "warn":
		level = slog.LevelWarn
	case "error":
		level = slog.LevelError
	}
	return slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: level}))
}

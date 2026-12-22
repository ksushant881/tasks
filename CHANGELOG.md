# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.3.0] - 2026-12-22

### Added
- Voice & text daily journal (`Journal` tab, `+ Good thing` quick capture, `Good things YYYY` yearly view, widget mic button, `record` + `just_audio` playback, and Drift v3 `journal_entries` storage).
- Server `journal_entries` sync, `003_journal.sql` migration, and `/api/v1/audio/{audio_id}` temporary audio handoff (`AUDIO_DIR`, 10 MiB per-file limit, 500 MiB cap).
- Laptop `tasks-vault` Vibe transcription pipeline (`vibe-server.exe transcribe`), `.gitignore` guard (`Journal/audio/`), and byte-preserving owned blocks in `Journal/YYYY/YYYY-MM-DD.md` and `Journal/Good things YYYY.md`.
- `Stats` tab (`fl_chart` weekly habit grid, 7-day moving average weight trend, reminder completion metrics, and `Year in review` screen).
- Explicit `someday` flag (`002_someday.sql`), `someday` parser keyword, and `No date` section in `Today` (undated tasks appear in `Today`).
- Safe read-only `tasks-vault sync --dry-run` with unified diffs (`2` lines context) and conflict logging.

### Fixed
- Android release-build widget habit/reminder callbacks (R8 ProGuard keep rules and SQLite WAL `busy_timeout=5000`).
- Responsive 4x1/4x2/4x3/4x4 widget layout (`minHeight=48dp`, `targetCellHeight=2`) and non-clipped short habit labels (`HF`, `W`, `AI`, `DH`, `R`, `G`).

## [0.2.0] - 2026-12-18

### Added
- Flutter Android app (`dev.selfhostit.tasks`) with Drift offline storage, LWW sync client, WorkManager background sync, and Settings (`Send everything to the server`).
- Today, Upcoming, Someday, Done (30-day undo), Quick add (live natural-language date chip and word highlighting), Edit, Habits (7-day grid + weight dialog with 0.05 step and typo guard), and Settings screens.
- Local notifications via `flutter_local_notifications` (`Done`, `Snooze 1 h`, `Tomorrow`), evening habit nudge, morning weight inline-reply prompt, and boot/time-zone rebuild receivers.
- Native Kotlin Jetpack Glance home-screen widget (2x2, 4x2, 4x3/4x4 responsive sizes) with translucent QuickAdd and WeightEntry activities.
- `tasks-vault` CLI (`sync --dry-run`, `add`, `status`) with three-way habit merge, byte-for-byte markdown preservation, `Reminders.md` mirror, and `scripts/install-vault-task.ps1`.

## [0.1.0] - 2026-12-18

### Added
- `tasksd` Go + SQLite sync server with `POST /api/v1/sync`, `GET /healthz`, and `tasksd token <device>`.
- Embedded SQLite schema migrations, WAL mode, and 90-day tombstone purging.
- Per-device bearer token authentication with constant-time hash comparison and per-IP failure backoff.
- Multi-stage distroless Dockerfile, CI workflow, Dependabot config, and architecture/API/runbook documentation.
- Architecture Decision Records `0001` through `0008`.

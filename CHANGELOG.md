# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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

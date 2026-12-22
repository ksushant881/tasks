# 0011. Voice journal with server audio handoff and local transcription

- Status: Accepted
- Date: 2026-12-22

## Context

Sushant wants a daily voice journal and a separate "good things" log for year-end review. Transcription should stay local (Vibe / Whisper on the laptop) rather than calling a third-party speech API, and audio files must never be committed to the Obsidian vault's git repository.

## Decision

1. Add `journal_entries` (kinds `journal` and `good_thing`) to SQLite (migration `003`), `/api/v1/sync`, and the Drift database.
2. Add authenticated audio handoff endpoints on `tasksd`:
   - `PUT /api/v1/audio/{audio_id}` (`phone` only, max 10 MiB streamed to disk via temp file + rename, 507 when audio directory reaches 500 MiB, idempotent).
   - `GET /api/v1/audio/{audio_id}` (`vault` only, streams audio).
   - `DELETE /api/v1/audio/{audio_id}` (`vault` only, deletes server copy after transcription).
3. `tasks-vault` downloads pending audio to `Journal/audio/` (after verifying `.gitignore` ignores `Journal/audio/`), transcribes locally via `vibe-server.exe transcribe`, pushes `text` + `transcript_status: "done"` via sync, deletes the server audio copy, and updates owned blocks in `Journal/YYYY/YYYY-MM-DD.md` and `Journal/Good things YYYY.md`.

## Consequences

- Server holds audio only transiently until the laptop syncs and deletes it.
- Streaming upload/download keeps server RSS within the 64 MiB container limit even during a 10 MiB upload.
- Traefik body-size middleware for `/api/v1/audio` must allow 11 MiB while `/api/v1/sync` remains 1 MiB.

## Alternatives considered

- **Cloud speech-to-text API**: sends private journal audio to an external service.
- **Syncing audio through JSON base64 in `/api/v1/sync`**: bloats memory and breaks the 1 MiB sync payload limit.

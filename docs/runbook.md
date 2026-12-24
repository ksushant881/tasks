# Runbook

## Create a device token

Run on a trusted machine using the `tasksd` binary:

```sh
tasksd token phone
```

Output prints `TOKEN=<raw-token>` (shown once) and `TOKEN_HASH=phone:<sha256hex>`. Add `TOKEN_HASH` to the `TOKEN_HASHES` environment variable (comma-separated across devices) and pass `TOKEN` to the client.

## Rotate or revoke a token

1. Generate a replacement hash with `tasksd token <device>`.
2. Update the `TOKEN_HASHES` secret in the deployment environment (or remove the compromised device entry to revoke it immediately).
3. Restart `tasksd` so the new environment takes effect.
4. Update the token on the active client device.

## Deploy by tag

1. Ensure `CHANGELOG.md` is updated and tests pass (`go test -race ./...`).
2. Tag a release (`vX.Y.Z`) and push the tag; CI builds and pushes `ghcr.io/ksushant881/tasks-server:vX.Y.Z`.
3. Update the image tag in `hetzner-deployment-config` and verify `GET /healthz` returns `200 {"status":"ok"}`.

## Restore from the phone

If the server database is lost or corrupted:

1. Stop `tasksd`, remove or move aside the corrupted `tasks.db` (and `-wal`/`-shm` files), and start `tasksd` to initialize a fresh schema (`cursor = 0`).
2. Open **Settings** on the phone app and tap **Send everything to the server** (resets the local cursor to `0`, marks all local reminders and habit entries dirty, and pushes them).
3. Run `tasks-vault sync` on the laptop to restore habit definitions and merge recent habit entries.

## Set up `tasks-vault` on Windows

1. Create `%APPDATA%\tasks-vault\config.json` (`server_url`, `vault_path`, `habit_skip_weekdays`) and `%APPDATA%\tasks-vault\token` (raw `vault` bearer token).
2. Build a console binary and test with it before the first real write: `go build -o tasks-vault.exe ./cmd/tasks-vault`, then `.\tasks-vault.exe sync --dry-run` (prints unified diffs without writing to the server or vault).
3. Build the binary for the scheduled task without a console window, so no window flashes every 15 minutes: `go build -ldflags "-H=windowsgui" -o "$env:LOCALAPPDATA\tasks-vault\bin\tasks-vault.exe" ./cmd/tasks-vault`. This build prints nothing in a terminal; use the console build from step 2 for dry runs.
4. Register the 15-minute + logon scheduled task for the current user by running `scripts/install-vault-task.ps1` (no admin rights needed).
5. To remove the scheduled task later, run `scripts/uninstall-vault-task.ps1`.

## Voice journal and audio cleanup

- `tasks-vault` only downloads journal audio when `<vault>/.gitignore` contains `Journal/audio/`. If missing, it logs a warning and skips audio download while continuing reminder and habit sync.
- Downloaded audio is stored under `Journal/audio/YYYY-MM-DD-<first8>.m4a` and transcribed via `vibe-server.exe transcribe -l en <model.path> <audio>` using `model.path` from `%APPDATA%\github.com.thewh1teagle.vibe\app_config.json`.
- If the Vibe model file is missing or transcription fails, `tasks-vault` logs the error, retries up to 3 times, and then marks `transcript_status = "failed"`. Re-download or select a model in Vibe and re-trigger sync if needed.
- After pushing the transcript, `tasks-vault` deletes the temporary file from `tasksd` (`DELETE /api/v1/audio/{audio_id}`). The phone removes local `.m4a` files 7 days after `transcript_status` becomes `done`.
- Server-side `AUDIO_DIR` holds temporary uploads up to 500 MiB total (10 MiB per file). If `/api/v1/audio/*` returns `507 Insufficient Storage`, run `tasks-vault sync` to drain pending audio or inspect `AUDIO_DIR`.

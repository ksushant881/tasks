# Runbook

## Create a device token

Run on a trusted machine using the `tasksd` binary:

```sh
tasksd token u1/phone
```

The name is `<user>/<role>` or `<user>/<role>-<label>` (role `phone`, `vault` or `sheet`; a label tells two phones apart). Names without a user, such as `phone`, mean user `u1`.

Output prints `TOKEN=<raw-token>` (shown once) and `TOKEN_HASH=u1/phone:<sha256hex>`. Add `TOKEN_HASH` to the `TOKEN_HASHES` environment variable (comma-separated across devices) and pass `TOKEN` to the client.

## Rotate or revoke a token

1. Generate a replacement hash with `tasksd token <device>`.
2. Update the `TOKEN_HASHES` secret in the deployment environment (or remove the compromised device entry to revoke it immediately).
3. Restart `tasksd` so the new environment takes effect.
4. Update the token on the active client device.

## Add a person

1. Pick the next free user id (`u2`, `u3`, ...). Keep who is who outside this repository.
2. Create one token per device, for example `tasksd token u2/phone` and `tasksd token u2/sheet`.
3. Add the `TOKEN_HASH` values to `TOKEN_HASHES` and restart `tasksd`.
4. On the phone, enter the server URL and the `phone` token in **Settings**. Without a laptop running `tasks-vault`, switch **Voice notes** off there: nothing would transcribe a recording.

## Remove a phone

Remove its entry (for example `u1/phone-old:...`) from `TOKEN_HASHES` and restart `tasksd`. The other devices of that person keep working.

## Upgrade to multi-user (migration 004)

1. Check that every name in `TOKEN_HASHES` is `phone`, `vault`, or the new form. Any other name stops the server at start.
2. Stop `tasksd` and copy `tasks.db`, `tasks.db-wal` and `tasks.db-shm` (those that exist) to a safe place. The previous image can't read the new schema, so this backup is the only way back.
3. Start the new image. The migration runs at start and either finishes or changes nothing. Existing data and the old tokens belong to user `u1`.
4. Check `GET /healthz`, then sync the phone and the laptop once. Both continue from their cursor, without a full resync.

To roll back, stop `tasksd`, put the backup in place, and start the old image. Changes made after the upgrade are then only on the devices; see **Restore from the phone**.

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
- Server-side `AUDIO_DIR` holds temporary uploads up to 500 MiB per user (10 MiB per file); other users than `u1` have a subfolder. If `/api/v1/audio/*` returns `507 Insufficient Storage`, run `tasks-vault sync` to drain pending audio or inspect `AUDIO_DIR`.

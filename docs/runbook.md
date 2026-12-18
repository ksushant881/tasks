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
2. Reset the sync cursor on the phone (or trigger a full push) so the phone sends all local reminders and habit entries with `since: 0`.
3. Run `tasks-vault sync` on the laptop to restore habit definitions and merge recent habit entries.

# Architecture

## Components

```
Phone app (Flutter + widget) --HTTPS--> Cloudflare --> Traefik --> tasksd (Go, SQLite)
                                                                                 ^
Laptop sync tool (tasks-vault, Go CLI) ---------------HTTPS----------------------+
```

- **`tasksd`**: Stateless HTTP server backed by a single SQLite database (`WAL` mode, `PRAGMA user_version` embedded migrations) on a persistent volume.
- **Phone app**: Offline-first Flutter app using local SQLite (`drift`), home-screen widget (Jetpack Glance on Android, WidgetKit on iPhone), voice/text journaling, analytics, and local `AlarmManager` notifications.
- **`tasks-vault`**: Laptop CLI scheduled every 15 minutes that merges habit entries with `Health/Daily Habits.md`, mirrors open reminders to `Planning/Reminders.md`, transcribes pending journal audio with Vibe, and updates owned blocks in `Journal/`. It also sends the Claude plan limits as the name of an inactive habit (`claude-usage`), and the percent used of each week as an entry of `claude-week` under the date of the reset, so the server needs no extra table.

## Data flow & sync protocol

1. Clients generate UUIDv4 IDs locally and record `updated_at` in epoch ms.
2. Clients call `POST /api/v1/sync` with their last `cursor` as `since` and any locally modified rows (reminders, habit entries, and journal entries). Phone audio uploads use `PUT /api/v1/audio/{audio_id}` (max 10 MiB, 500 MiB cap per user).
3. `tasksd` validates all inputs, takes the user and role from the token (`vault` or `sheet` owns `habits`), and runs one SQLite transaction applying LWW on `updated_at`.
4. Accepted rows receive a monotonic `rev`. The server returns all rows with `rev > since` and the new `cursor`.
5. `tasks-vault` downloads pending journal audio (`GET /api/v1/audio/{audio_id}`), runs `vibe-server.exe transcribe`, pushes the transcript back, deletes the server audio (`DELETE /api/v1/audio/{audio_id}`), and writes owned blocks in `Journal/YYYY/YYYY-MM-DD.md` and `Journal/Good things YYYY.md`.
6. Tombstones older than 90 days are purged on startup and daily; clients behind the purge horizon receive `full_resync: true` with all live rows.

## Threat model

- **Stolen phone**: The bearer token is stored in Android Keystore (`flutter_secure_storage`). Revoke the device immediately by removing its `phone:<sha256hex>` entry from `TOKEN_HASHES` and restarting `tasksd`.
- **Other users of the same server**: The user comes only from the token, and every query and audio path is limited to that user. The server's owner can still read everyone's data.
- **Leaked token**: Server config stores only SHA-256 hashes, never raw tokens, and request logs omit tokens, titles, and notes. Rotate by generating a new token with `tasksd token <device>` and replacing the hash.
- **Wrong phone clock**: Incoming `updated_at` values more than 24 hours in the future are clamped to server time so a skewed clock cannot permanently win LWW conflicts.
- **Replayed request**: Sync is idempotent under LWW—replaying an older payload with the same or lower `updated_at` leaves newer server state untouched.
- **Endpoint hammering**: Traefik enforces outer rate limits and a 1 MiB body limit; `tasksd` enforces `MaxBytesReader` (1 MiB), request timeouts, and per-IP auth failure backoff (10 failures/min per `CF-Connecting-IP` -> `429`).

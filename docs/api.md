# Sync API

`tasksd` exposes two HTTP endpoints. No CORS headers are emitted. All responses include standard security headers (`X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-store`, `Content-Security-Policy: default-src 'none'`, `Referrer-Policy: no-referrer`).

## `GET /healthz`

Unauthenticated health check. Verifies SQLite connectivity.

**Responses**
- `200 OK`: `{"status":"ok"}`
- `503 Service Unavailable`: `{"error":"database unavailable"}`

## `POST /api/v1/sync`

Executes a bidirectional sync in a single SQLite transaction.

**Headers**
- `Authorization: Bearer <token>` (required)
- `Content-Type: application/json`

**Limits**
- Request body: 1 MiB max.
- Combined rows (`reminders` + `habits` + `habit_entries`): 1,000 max per call.
- `title`: 1–500 characters; `notes`: 0–4,000 characters.
- `due_date` / `date`: `YYYY-MM-DD`; `remind_time`: `HH:MM` (`00:00`–`23:59`).
- `someday`: boolean (optional, defaults to `false`). When `true`, `due_date` must be `null`.
- `journal_entries`: array of journal/good-thing entries (`id`, `kind` = `journal` | `good_thing`, `date`, `created_at`, `text` 0–20,000 chars, `audio_id`, `audio_seconds`, `transcript_status` = `none` | `pending` | `done` | `failed`, `deleted`, `updated_at`, `rev`). Both `phone` and `vault` may write `journal_entries`.
- Invalid input returns `400 Bad Request` with `{"error":"..."}` and applies nothing.

**Users and roles**

The token decides the user and the role; nothing in the request does. Every request reads and writes only that user's rows.

| Role | May send | Receives | Audio |
| --- | --- | --- | --- |
| `phone` | reminders, habit entries, journal | everything | upload |
| `vault` | everything | everything | download, delete |
| `sheet` | habits | habits and habit entries (`reminders` and `journal_entries` are empty) | none |

**Authorization rules**
- Missing or invalid token: `401 Unauthorized`.
- More than 10 failed auth attempts per minute from the same IP (`CF-Connecting-IP` or remote IP): `429 Too Many Requests` with `Retry-After: 60`.
- A `phone` sending `habits`, or a `sheet` sending anything else than `habits`: `403 Forbidden` and nothing applied.

**Conflict resolution & cursors**
- Last-writer-wins (LWW) on `updated_at` (epoch ms). Ties keep the stored row.
- Incoming `updated_at` more than 24 hours in the future is clamped to server time.
- Accepted rows receive `rev = next global counter`. The counter is shared by all users, so `cursor` can move without new rows.
- Response returns all rows with `rev > since` (including rows just accepted).
- Deletes use `deleted: true` tombstones, purged after 90 days. If `since` is older than the purge horizon, the server sets `"full_resync": true` and returns all live rows.

**Example request**

```json
{
  "since": 0,
  "device": "phone",
  "reminders": [
    {
      "id": "11111111-1111-4111-8111-111111111111",
      "title": "Pay rent",
      "notes": "",
      "due_date": "2026-12-20",
      "remind_time": "09:00",
      "completed_at": null,
      "deleted": false,
      "updated_at": 1766059200000
    }
  ],
  "habits": [],
  "habit_entries": [
    {
      "date": "2026-12-18",
      "habit_id": "gym",
      "value": "x",
      "updated_at": 1766059200000
    }
  ]
}
```

**Example response**

```json
{
  "cursor": 2,
  "reminders": [
    {
      "id": "11111111-1111-4111-8111-111111111111",
      "title": "Pay rent",
      "notes": "",
      "due_date": "2026-12-20",
      "remind_time": "09:00",
      "completed_at": null,
      "deleted": false,
      "updated_at": 1766059200000,
      "rev": 1
    }
  ],
  "habits": [],
  "habit_entries": [
    {
      "date": "2026-12-18",
      "habit_id": "gym",
      "value": "x",
      "updated_at": 1766059200000,
      "rev": 2
    }
  ],
  "journal_entries": []
}
```

## Audio Handoff Endpoints

- `PUT /api/v1/audio/{audio_id}` (`phone` only): streams up to 10 MiB (`audio/mp4`) to disk. Idempotent (`200 OK`). Returns `507` if the user's recordings reach 500 MiB, `400` on invalid UUIDv4, `403` for non-`phone` devices and for a user without a `vault` token, `413` if body exceeds 10 MiB.
- `GET /api/v1/audio/{audio_id}` (`vault` only): streams the stored `.m4a` file (`404` if missing or another user's, `403` for non-`vault`).
- `DELETE /api/v1/audio/{audio_id}` (`vault` only): deletes the server copy after transcription (`200 OK`).

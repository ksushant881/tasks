# 0012. Several users, decided by the token

- Status: Accepted
- Date: 2026-12-25

## Context

The server was built for one person. More people should use the same server without seeing each other's data, and one of them keeps habits in a Google Sheet instead of a vault. The first user's phone and laptop must keep working without a new token.

## Decision

1. Every row in `reminders`, `habits`, `habit_entries` and `journal_entries` has a `user_id` (migration `004`), which is part of the primary key. Existing rows belong to `u1`.
2. The user comes only from the token. `TOKEN_HASHES` entries are `user/role:hash` or `user/role-label:hash`; `phone:hash` and `vault:hash` still work and mean `u1`. User ids are opaque (`u1`, `u2`), not names.
3. Roles decide what a token may do: `phone` (reminders, ticks, journal, audio upload), `vault` (the same data plus habits and audio download), `sheet` (writes habits, reads habits and ticks, nothing else).
4. `rev` and the purge horizon stay global. A cursor therefore moves when another user syncs, but the response holds only the caller's rows.
5. Audio of other users is stored in `AUDIO_DIR/<user>/`; `u1` keeps `AUDIO_DIR` itself. The 500 MiB cap is per user. Uploads are refused for a user without a `vault` token, because nothing would transcribe them.

## Consequences

- An image from before migration `004` can't read the new database. Rolling back needs the backup made before the upgrade.
- Whoever runs the server can read every user's data. Users should know that.
- Adding a person needs a changed secret and a restart; there is no sign-up.

## Alternatives considered

- **One server and database per person**: strongest separation, but one more deployment, volume and hostname for each person.
- **User accounts with passwords**: needs login, reset and session handling for a handful of people who only need a token.

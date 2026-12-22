# 0010. Undated reminders in Today with explicit Someday flag

- Status: Accepted
- Date: 2026-12-22

## Context

Previously, reminders without a `due_date` were automatically routed to the "Someday" list. In daily use, quick tasks entered without a date ("buy milk") are expected to appear in Today (matching Microsoft To Do), while long-term "Someday" items are an explicit choice.

## Decision

1. Add a boolean `someday` field (default `false`) to `reminders` in the server schema (migration `002`), sync JSON payload, and local Drift database (schema v2).
2. Validation rule: `someday = true` requires `due_date` to be `null`.
3. Undated reminders with `someday = false` appear in Today under a "No date" section (never marked overdue) and in the widget after Today's dated items.
4. Reminders are marked `someday = true` only when the user types the `someday` keyword in Quick Add or explicitly moves an item to Someday in Edit.
5. Older clients that omit `someday` in sync requests are accepted with `someday = false`.

## Consequences

- Existing undated reminders migrate cleanly to "No date" (`someday = false`) without data loss.
- Server migration `002` must be deployed before clients rely on syncing `someday = true` across devices.

## Alternatives considered

- **Special sentinel `due_date` (e.g. `9999-12-31`)**: mixes date formatting with list membership and complicates overdue/upcoming queries.
- **Client-only Someday tag in `notes`**: fragile and visible in user notes.

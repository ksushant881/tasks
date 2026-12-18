# 5. Vault written only by laptop tool

Date: 2026-12-18

## Status

Accepted

## Context

Habit logs (`Health/Daily Habits.md`) and the open reminders mirror (`Planning/Reminders.md`) live inside an Obsidian vault synced via OneDrive on a Windows laptop. The vault is frequently open in Obsidian while edits happen.

## Decision

Keep the server (`tasksd`) completely decoupled from the Obsidian vault. A standalone Go CLI (`tasks-vault`) running on the laptop via Windows Task Scheduler (every 15 minutes and at logon) syncs with `tasksd` over HTTPS and reads/writes the local vault files using atomic temp-file writes and mtime checks.

## Consequences

- Avoids OneDrive/git merge conflicts and eliminates the need to mount or mirror the vault on the remote server.
- `tasks-vault` shares the same Go module and sync model types as `tasksd`.
- Vault updates only happen when the laptop is online and running, which matches when the user views Obsidian.

## Alternatives considered

- **Server commits to a vault git repo**: Conflicts with OneDrive sync and open Obsidian buffers.
- **Obsidian community plugin**: Only runs while Obsidian is open, and storing bearer tokens inside `.obsidian/` risks accidental sync or commit.

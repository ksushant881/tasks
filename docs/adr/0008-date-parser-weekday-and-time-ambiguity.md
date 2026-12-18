# 8. Date parser weekday and time ambiguity rules

Date: 2026-12-18

## Status

Accepted

## Context

Natural-language date parsing leaves two edge cases open when interpreting short phrases relative to `now`:

1. `"this <weekday>"` when `now` is already that weekday (for example, `"demo this friday"` on a Friday).
2. A bare hour after `"at"` without `am`/`pm` (for example, `"standup at 9"` or `"call at 5"`).

## Decision

1. `"this <weekday>"`, `"next <weekday>"`, and bare `"<weekday>"` all resolve to the next strictly future occurrence of that weekday (`1..7` days ahead, never today).
2. A bare hour `1..12` after `"at"` without `am`/`pm` maps `8..12` to morning (`08:00`–`12:00`) and `1..7` to afternoon/evening (`13:00`–`19:00`). Explicit 24-hour (`17:00`) and `am`/`pm` (`5pm`, `9pm`) forms always take precedence.

## Consequences

- `"this friday"` on a Friday behaves identically to `"friday"` and `"next friday"`, avoiding accidental same-day scheduling when the user meant next week; `"today"` remains the explicit way to pick today.
- `"at 9"` resolves to `09:00` and `"at 5"` resolves to `17:00` without requiring `am`/`pm`, matching typical daytime reminder hours.

## Alternatives considered

- **Treat `"this <weekday>"` on the same weekday as today**: Conflicts with the bare `"<weekday>"` never-today rule and surprises users who type `"this friday"` on Friday morning meaning next week.
- **Always treat bare `"at N"` as 24-hour (`09:00`, `05:00`)**: `"at 5"` at `05:00` is rarely intended for reminders.

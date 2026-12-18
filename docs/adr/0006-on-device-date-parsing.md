# 6. On-device date parsing

Date: 2026-12-18

## Status

Accepted

## Context

Quick add must feel instant: as the user types a reminder like "call bank in 2 weeks at 5pm", the extracted date and time should appear immediately as a chip before saving, and it must work offline.

## Decision

Implement natural-language date and time parsing deterministically on the phone in a pure Dart module (`lib/domain/dateparse/`), tested against a shared JSON fixture of cases.

## Consequences

- Zero network latency; works completely offline with live highlighting as the user types.
- Deterministic behavior verified by unit tests and fuzz testing.
- If other clients (such as a future Obsidian plugin) need the same parser, the shared JSON test fixture allows porting the rules accurately.

## Alternatives considered

- **Server-side parsing**: Fails offline and adds round-trip delay to every keystroke.
- **LLM-based parsing**: Slow, requires network connectivity, and is non-deterministic.

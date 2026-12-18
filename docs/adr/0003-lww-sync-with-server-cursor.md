# 3. Last-writer-wins sync with server cursor

Date: 2026-12-18

## Status

Accepted

## Context

Both the phone and the laptop tool can create or modify reminders and habit entries while offline. We need a simple, deterministic sync protocol that works over a single HTTPS endpoint without distributed locks or complex CRDT state.

## Decision

Use a single `POST /api/v1/sync` endpoint executed in one SQLite transaction per request. Clients generate UUIDv4 IDs and record `updated_at` in epoch milliseconds. The server resolves conflicts using last-writer-wins (LWW) on `updated_at` (ties keep the stored row), clamps incoming `updated_at` values more than 24 hours in the future to server time, and assigns each accepted row a monotonically increasing integer `rev`. Clients send their last `cursor` as `since` and receive all rows with `rev > since`. Deletes are soft tombstones purged after 90 days; clients whose `since` predates the purge horizon receive `full_resync: true` and all live rows.

## Consequences

- One round-trip synchronizes both pushes and pulls atomically.
- Clamping future timestamps prevents a misconfigured device clock from permanently winning all conflicts.
- LWW is simple to reason about and test, though simultaneous edits to different fields of the same reminder on two devices will keep only the newer version of the whole row.

## Alternatives considered

- **Field-level CRDTs**: Unnecessary complexity for single-user reminders and habit ticks.
- **Timestamp-based pull cursors**: Vulnerable to clock skew between clients and server, causing missed updates.

# 1. Go and SQLite server

Date: 2026-12-18

## Status

Accepted

## Context

The sync server runs on a small single-node Kubernetes cluster with roughly 2.4 GB of free RAM that already swaps under load. It serves a single user's phone and laptop clients with small, low-frequency payloads. Memory footprint, cold start, and operational simplicity matter far more than horizontal scaling.

## Decision

Build `tasksd` in Go using the standard library `net/http` server and `modernc.org/sqlite` (pure Go, no cgo), storing state in a single SQLite database in WAL mode on a 1 GiB persistent volume. Build a static `linux/amd64` binary into a `gcr.io/distroless/static-debian12:nonroot` container image with `GOMEMLIMIT=40MiB`, a 2 MB SQLite page cache, and a single open write connection.

## Consequences

- Idle RSS stays under 30 MB and container image size stays around 15-20 MB.
- Zero external database dependencies or cgo cross-compilation issues.
- Single-writer SQLite limits write concurrency, which is acceptable for one user and makes transactional sync straightforward.

## Alternatives considered

- **Spring Boot or Quarkus JVM**: 150-300 MB RSS is too heavy for the host's memory budget. Quarkus native reduces RAM but adds build complexity and slower iteration.
- **Node.js**: ~60-80 MB baseline RSS and runtime dependency overhead.
- **Shared Postgres**: Adds a network hop and an external dependency for a single-user dataset of a few thousand rows.

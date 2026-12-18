# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `tasksd` Go + SQLite sync server with `POST /api/v1/sync`, `GET /healthz`, and `tasksd token <device>`.
- Embedded SQLite schema migrations, WAL mode, and 90-day tombstone purging.
- Per-device bearer token authentication with constant-time hash comparison and per-IP failure backoff.
- Multi-stage distroless Dockerfile, CI workflow, Dependabot config, and architecture/API/runbook documentation.
- Architecture Decision Records `0001` through `0007`.

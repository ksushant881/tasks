# Tasks

Personal reminders and daily habit tracking across Android and Obsidian, backed by a lightweight Go + SQLite sync server.

## Quick start

Generate a device token:

```sh
go run ./cmd/tasksd token phone
```

Run the server:

```sh
DATABASE_PATH=./tasks.db TOKEN_HASHES="phone:<sha256hex>" go run ./cmd/tasksd
```

Check health:

```sh
curl http://localhost:8080/healthz
```

## Documentation

- [Architecture](docs/architecture.md)
- [Sync API](docs/api.md)
- [Runbook](docs/runbook.md)
- [Architecture Decision Records](docs/adr/)

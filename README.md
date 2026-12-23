# Tasks

Personal reminders, daily habit tracking, wake-up goal & bedtime reminders, voice/text journaling, and analytics across Android and Obsidian, backed by a lightweight Go + SQLite sync server.

![Tasks Today screen](docs/images/app-today.png)

## Quick start

### Server (`tasksd`)

Generate device tokens:

```sh
go run ./cmd/tasksd token phone
go run ./cmd/tasksd token vault
```

Run the server:

```sh
DATABASE_PATH=./tasks.db TOKEN_HASHES="phone:<sha256hex>,vault:<sha256hex>" go run ./cmd/tasksd
```

### Android app

```sh
cd app
flutter pub get
flutter build apk --release --split-per-abi --split-debug-info=build/debug-info
```

### Vault sync tool (`tasks-vault`)

```sh
go build -o tasks-vault.exe ./cmd/tasks-vault
tasks-vault.exe sync --dry-run
```

## Documentation

- [Architecture](docs/architecture.md)
- [Sync API](docs/api.md)
- [Runbook](docs/runbook.md)
- [Architecture Decision Records](docs/adr/)

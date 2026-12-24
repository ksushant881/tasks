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

### iPhone (unsigned IPA)

1. In GitHub, open **Actions** -> **iOS Unsigned Build** -> **Run workflow** (or push an `ios-*` tag), then download the `tasks-ios-unsigned-ipa` artifact (`Tasks.ipa`).
2. Install `Tasks.ipa` on iPhone with **SideStore** using a free Apple ID (re-sign every 7 days).
3. Not yet available on iOS: the home-screen widget (WidgetKit extension), and background sync runs only when iOS schedules `BGTaskScheduler` (the app also syncs on launch and resume).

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

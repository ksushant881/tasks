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
   Tasks uses 2 App IDs (app + widget) of the 10 a free Apple ID can register per week, and SideStore itself takes one of the 3 app slots. Keep the widget when SideStore asks about app extensions.
3. Add the widget: hold the home screen, **Edit** -> **Add Widget** -> **Tasks** (small, medium, large), or **Customise** the lock screen (circle, rectangle). Ticking in the widget needs iOS 17. Open the app once after installing, so the widget has data.
4. Background sync runs only when iOS schedules `BGTaskScheduler`; the app also syncs on launch, on resume and after a tick in the widget.

### Vault sync tool (`tasks-vault`)

```sh
go build -o tasks-vault.exe ./cmd/tasks-vault
tasks-vault.exe sync --dry-run
```

### Google Sheet instead of a vault

`sheets/Code.gs` keeps habits and ticks in step with a Google Sheet. Setup: [Your habits in a Google Sheet](docs/google-sheet.md). Tests: `node --test sheets/Code.test.js`.

## Documentation

- [Architecture](docs/architecture.md)
- [Sync API](docs/api.md)
- [Runbook](docs/runbook.md)
- [Architecture Decision Records](docs/adr/)

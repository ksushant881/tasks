# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Android widget `Claude limits`: what is left of the 5-hour and weekly limit with bars and reset times; larger sizes add the pace and when it was checked. Add it from the launcher's widget list or in Settings.
- `Stats` shows how much of the weekly Claude limit gets used: the average of the last 8 finished weeks, each week as a bar, and the running week. `tasks-vault` keeps the percent used of every week from now on.

### Changed
- The home-screen widget lists the newest or last edited reminders first instead of the overdue ones; tomorrow's stay at the end.
- `Stats` is easier to read: one line with a bar per habit (a tap opens streaks and a month calendar with day numbers), big numbers with plain labels for weight and reminders. The separate `Wake-up` card is gone; the wake habit is in the habit list.
- The app's colours follow the time of day: gold from 05:00, blue from 11:00, orange from 17:00, violet from 20:00, with a little of that colour behind the title. Light or dark still follows the phone; widgets and icon stay blue.

## [0.4.0] - 2026-12-28

### Added
- Claude plan limits: what is left of the 5-hour and weekly limit and when each resets, on `Today` and (Android) in a silent notification that stays, with a pace: how much may go unused, or when it runs out, and one alert in the last day of the week when over 20% may go unused. `tasks-vault` reads them with `claude -p "/usage"` on every sync when Claude Code is installed.
- Google Sheet sync (`sheets/Code.gs`, an Apps Script): columns become habits in the app, ticks from the app fill the rows. Setup guide in `docs/google-sheet.md`.
- Several people can use one server: each token belongs to a user and a role (`phone`, `vault`, `sheet`), and every query is limited to that user (migration `004_users.sql`). Tokens named `phone` and `vault` keep working. Back up the database before the upgrade; see the runbook.
- `Voice notes` switch in Settings: off hides the record buttons in the app and on the widget.
- iPhone widget (`app/ios/TasksWidget`): small, medium and large on the home screen, circle and rectangle on the lock screen, with habit and reminder ticks, `I'm up`, quick add, voice journal and weight buttons.
- Habits named "No ..." (things to avoid) are ticked by default each day; untick one on a day you slipped.
- `Move goal gradually` in Settings > Wake-up: the wake goal moves in 5-minute steps to a target time between two dates, and bedtime, check-in, tick deadline and widget button follow it.
- `tasks-vault` sends a habit as inactive when its column is removed or renamed in `Daily Habits.md`.
- iOS app target (`app/ios/`), `DarwinNotificationCategory` background actions, 60-notification iOS alarm cap (`capAlarmPlanForIos`), app-resume sync, `home_widget`/exact-alarm platform guards, iPhone safe-area/keyboard layout tests, and `.github/workflows/ios.yml` unsigned `Tasks.ipa` workflow.
- Wake-up goal in Settings (wake habit picker, goal time, grace window, sleep length, computed bedtime/reminder), bedtime reminder & `"I'm up"` check-in notifications, morning `"I'm up"` widget button, deadline enforcement on habit ticks, and `Wake-up` summary card in `Stats`.
- Default previous year in January and Previous/Next year navigation on `Year in review` and `Good things`.

### Changed
- New look: Tasks' own palette, blue-black neutrals with one blue accent, in light and dark (no longer taken from the wallpaper), on the app, its icon and the home-screen widgets; `dynamic_color` removed.
- `Today` fits on about one phone screen: a date line instead of the summary card, one reminder list that shows the first 5 (`Show N more`), only the habits still open (`Show all`), and the Claude limits in one card that opens on a tap.
- `Habits`: progress card, habit cards with streak and last-7-days dots (long-press a card to change its mark), filled 7-day grid.
- `Upcoming`, `Someday` and `Done` show reminders in cards under readable date headings.

### Fixed
- The microphone button of the home-screen widget starts a recording instead of only opening the app.
- iPhone background sync when the app is closed or the phone is locked, and after SideStore changed the bundle id.
- A sync no longer removes notifications that are still on screen; only those of finished reminders and a done wake-up go away.
- `Year in review` counts an unticked 31 December of a past year as missed.
- Weekly reminder chart in `Stats` has whole numbers on its axis.
- A late wake tick on a past day names that day in its message.

## [0.3.0] - 2026-12-23

### Added
- Voice & text daily journal (`Journal` tab, `+ Good thing` quick capture, `Good things YYYY` yearly view, widget mic button, `record` + `just_audio` playback, and Drift v3 `journal_entries` storage).
- Server `journal_entries` sync, `003_journal.sql` migration, and `/api/v1/audio/{audio_id}` temporary audio handoff (`AUDIO_DIR`, 10 MiB per-file limit, 500 MiB cap).
- Laptop `tasks-vault` Vibe transcription pipeline (`vibe-server.exe transcribe`), `.gitignore` guard (`Journal/audio/`), and byte-preserving owned blocks in `Journal/YYYY/YYYY-MM-DD.md` and `Journal/Good things YYYY.md`.
- `Stats` tab (`fl_chart` weekly habit grid, 7-day moving average weight trend, reminder completion metrics, and `Year in review` screen).
- Explicit `someday` flag (`002_someday.sql`), `someday` parser keyword, and `No date` section in `Today` (undated tasks appear in `Today`).
- Safe read-only `tasks-vault sync --dry-run` with unified diffs (`2` lines context) and conflict logging.

### Fixed
- Android release-build widget habit/reminder callbacks (R8 ProGuard keep rules and SQLite WAL `busy_timeout=5000`).
- Responsive 4x1/4x2/4x3/4x4 widget layout (`minHeight=48dp`, `targetCellHeight=2`) and non-clipped short habit labels.
- Widget refreshes itself after its own checkbox taps (snapshot read through Glance state), and open app screens pick up widget changes on resume.
- Habit marks are unique among active habits (`Wa`/`Wr` instead of two `W`), and widget captions never repeat the mark.
- Audio uploads and downloads get a 5-minute deadline instead of the server-wide 10 s read timeout, and parallel uploads no longer wait on each other.
- Stats count a habit from its first logged day, keep today open until ticked, and count ticks on skip weekdays; percentages show a dash when there is nothing to count. Weight is plotted on a date axis with gaps.
- Transcribed voice notes embed their audio in the daily vault note.
- Release APKs are built with `--split-debug-info` (arm64 about 22.3 MB).

## [0.2.0] - 2026-12-18

### Added
- Flutter Android app (`dev.selfhostit.tasks`) with Drift offline storage, LWW sync client, WorkManager background sync, and Settings (`Send everything to the server`).
- Today, Upcoming, Someday, Done (30-day undo), Quick add (live natural-language date chip and word highlighting), Edit, Habits (7-day grid + weight dialog with 0.05 step and typo guard), and Settings screens.
- Local notifications via `flutter_local_notifications` (`Done`, `Snooze 1 h`, `Tomorrow`), evening habit nudge, morning weight inline-reply prompt, and boot/time-zone rebuild receivers.
- Native Kotlin Jetpack Glance home-screen widget (2x2, 4x2, 4x3/4x4 responsive sizes) with translucent QuickAdd and WeightEntry activities.
- `tasks-vault` CLI (`sync --dry-run`, `add`, `status`) with three-way habit merge, byte-for-byte markdown preservation, `Reminders.md` mirror, and `scripts/install-vault-task.ps1`.

## [0.1.0] - 2026-12-18

### Added
- `tasksd` Go + SQLite sync server with `POST /api/v1/sync`, `GET /healthz`, and `tasksd token <device>`.
- Embedded SQLite schema migrations, WAL mode, and 90-day tombstone purging.
- Per-device bearer token authentication with constant-time hash comparison and per-IP failure backoff.
- Multi-stage distroless Dockerfile, CI workflow, Dependabot config, and architecture/API/runbook documentation.
- Architecture Decision Records `0001` through `0008`.

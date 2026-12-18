# 2. Flutter app with native Glance widget

Date: 2026-12-18

## Status

Accepted

## Context

The primary daily interaction with Tasks is the Android home-screen widget showing today's reminders and habit chips. The companion phone app needs offline-first local storage, background sync, local alarms, and a Material 3 UI matching the system dynamic color scheme.

## Decision

Build the phone app in Flutter (Android only, minSdk 26) with `drift` for local SQLite storage, Riverpod for state, and pure Dart domain logic in `lib/domain/`. Build the home-screen widget natively in Kotlin using Jetpack Glance (`SizeMode.Responsive`), fed by snapshots from Dart via `home_widget` and dispatching tap actions back to a Dart background callback.

## Consequences

- The widget renders crisp, first-party Material 3 dynamic-color surfaces and responsive layouts across 2x2, 4x2, and 4x3/4x4 sizes.
- Domain logic (date parsing, merge rules, widget snapshot building) is pure Dart and runs under `dart test` without Android or Flutter UI dependencies.
- Requires maintaining a small Kotlin bridge for the Glance widget alongside the Flutter codebase.

## Alternatives considered

- **Native Kotlin-only app**: Eliminates the Flutter/Kotlin boundary for the widget, but adds a second mobile UI stack alongside existing Flutter projects.
- **PWA**: Cannot provide an Android home-screen widget or reliable exact local alarms.
- **XML RemoteViews or Flutter-rendered bitmap**: RemoteViews require more boilerplate for a dated look; rendered bitmaps look blurry and cannot handle per-item tap targets cleanly.

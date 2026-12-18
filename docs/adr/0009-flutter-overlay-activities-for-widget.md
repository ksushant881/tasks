# 9. Flutter overlay activities for widget dialogs

Date: 2026-12-18

## Status

Accepted

## Context

Tapping `+` or a numeric habit chip on the home-screen widget opens a quick-add sheet or weight entry dialog over the home screen. Implementing these as native Android views duplicated validation, lacked natural-language date parsing and the weight typo guard, and used hard-coded colors.

## Decision

Implement `QuickAddActivity` and `WeightEntryActivity` as transparent `FlutterActivity` subclasses (`BackgroundMode.transparent`), each launching a dedicated `@pragma('vm:entry-point')` Dart entrypoint (`quickAddMain` / `weightMain`) that renders the existing `QuickAddSheet` and `WeightDialog` widgets with Material 3 dynamic theming, then closes via `SystemNavigator.pop()`. Keep both activities and `HomeWidgetBackgroundReceiver` `android:exported="false"` so only PendingIntents created by the app's own widget can invoke them.

## Consequences

- Widget quick add reuses the full Dart natural-language date parser, chip preview, and word highlighting.
- Widget weight entry reuses the 0.05 step controls, 0–500 validation, and >3 kg typo guard.
- Both dialogs respect system light/dark mode and dynamic Material 3 colors automatically.
- Cold launch pays Flutter engine initialization once; subsequent warm launches reuse cached engines (`FlutterEngineCache`).

## Alternatives considered

- **Native Kotlin Compose/View dialogs**: Requires duplicating the date parser, weight typo guard, and Material 3 theme logic in Kotlin.

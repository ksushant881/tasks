# 7. Local alarms instead of push notifications

Date: 2026-12-18

## Status

Accepted

## Context

Reminders need to notify the user on the due date/time, and an optional evening nudge reminds the user of unticked habits. The app is Android-only, single-user, and already stores all reminders locally.

## Decision

Schedule all reminder notifications and habit nudges locally on the phone using Android `AlarmManager` via `flutter_local_notifications`, rebuilding alarms on app start, sync, boot, and time/time-zone changes. Fall back to inexact alarms if exact alarm permission is denied.

## Consequences

- No Firebase Cloud Messaging, Google Play Services push dependency, or server-side scheduler/cron required.
- Notifications fire reliably even when the phone is offline.
- Alarms must be explicitly rescheduled after device reboot or time-zone changes.

## Alternatives considered

- **Firebase Cloud Messaging (FCM)**: Adds a third-party cloud dependency, requires the server to track push tokens and schedule jobs, and fails when offline.

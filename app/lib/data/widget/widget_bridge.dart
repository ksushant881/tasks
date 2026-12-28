import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../../core/clock.dart';
import '../../core/platform.dart';
import '../../domain/claude/claude_usage.dart';
import '../../domain/dateparse/date_parser.dart';
import '../../domain/habits/default_ticks.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/wake/wake_rules.dart';
import '../../domain/widget/widget_snapshot.dart';
import '../db/app_database.dart';
import '../repositories/tasks_repository.dart';
import '../settings/app_settings.dart';
import '../sync/background_sync.dart';
import '../sync/sync_client.dart';
import '../sync/sync_service.dart';

const String widgetSnapshotKey = 'tasks_snapshot';
const String widgetTimelineKey = 'tasks_timeline';
const String iosWidgetKind = 'TasksWidget';
const String qualifiedAndroidWidgetName =
    'dev.selfhostit.tasks.widget.TasksWidgetReceiver';
const String claudeSnapshotKey = 'claude_snapshot';
const String qualifiedAndroidClaudeWidgetName =
    'dev.selfhostit.tasks.widget.ClaudeWidgetReceiver';

final RegExp _weightValueRegex = RegExp(
  r'^(?:0|[1-9][0-9]{0,2})(?:\.[0-9]{1,2})?$',
);

/// Validates and applies a widget tap [uri] against [db].
/// Returns true if a valid mutation was persisted.
Future<bool> handleWidgetUri(
  Uri? uri, {
  required AppDatabase db,
  required DateTime Function() now,
}) async {
  if (uri == null || uri.scheme != 'tasks') return false;
  final current = now();
  final repo = TasksRepository(db: db, now: () => current);
  await repo.fillDefaultTicks();

  switch (uri.host) {
    case 'complete':
      final id = uri.queryParameters['id']?.trim() ?? '';
      if (id.isEmpty) return false;
      final all = await db.getAllReminders();
      final target = all.where((r) => r.id == id && !r.deleted).firstOrNull;
      if (target == null || target.completedAt != null) return false;
      await repo.toggleComplete(target);
      return true;

    case 'habit':
      final id = uri.queryParameters['id']?.trim() ?? '';
      if (id.isEmpty) return false;
      final habits = await db.getAllHabits();
      final habit = habits
          .where((h) => h.id == id && h.active && h.kind == 'check')
          .firstOrNull;
      if (habit == null) return false;
      final todayStr = formatIsoDate(current);
      final entries = await db.getAllHabitEntries();
      final existing = entries
          .where((e) => e.date == todayStr && e.habitId == id)
          .firstOrNull;
      final currentlyDone = existing?.value == 'x';
      final wake = await AppSettingsStore(db).loadWakeSettings();
      if (isWakeFeatureActive(
            enabled: wake.enabled,
            wakeHabitId: wake.habitId,
            habits: habits,
          ) &&
          id == wake.habitId &&
          !canTickWakeHabit(
            now: current,
            day: current,
            goalTime: wake.goalFor(current),
            graceMinutes: wake.graceMinutes,
            currentlyDone: currentlyDone,
          )) {
        return false;
      }
      final nextVal = currentlyDone ? '' : 'x';
      await repo.setHabitValue(date: todayStr, habitId: id, value: nextVal);
      return true;

    case 'add':
      final rawTitle = uri.queryParameters['title']?.trim() ?? '';
      if (rawTitle.isEmpty || rawTitle.runes.length > 500) return false;
      final parsed = parseDate(rawTitle, current);
      final finalTitle = parsed.title.isEmpty ? rawTitle : parsed.title;
      if (finalTitle.runes.length > 500) return false;
      final dueDate = uri.queryParameters['due'] ?? parsed.dueDate;
      final remindTime = uri.queryParameters['time'] ?? parsed.remindTime;
      await repo.createReminder(
        title: finalTitle,
        dueDate: (dueDate != null && dueDate.isNotEmpty) ? dueDate : null,
        remindTime: (remindTime != null && remindTime.isNotEmpty)
            ? remindTime
            : null,
        someday: parsed.someday && (dueDate == null || dueDate.isEmpty),
      );
      return true;

    case 'weight':
      final id = uri.queryParameters['id']?.trim() ?? '';
      final value = uri.queryParameters['value']?.trim() ?? '';
      if (id.isEmpty || !_weightValueRegex.hasMatch(value)) return false;
      final numVal = double.tryParse(value);
      if (numVal == null || numVal < 0 || numVal > 500) return false;
      final habits = await db.getAllHabits();
      final habit = habits
          .where((h) => h.id == id && h.active && h.kind == 'number')
          .firstOrNull;
      if (habit == null) return false;
      await repo.setHabitValue(
        date: formatIsoDate(current),
        habitId: id,
        value: value,
      );
      return true;

    default:
      return false;
  }
}

@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  if (uri == null) return;
  final db = AppDatabase(openAppDatabase());
  try {
    final now = systemNow();
    final changed = await handleWidgetUri(uri, db: db, now: () => now);
    if (!changed) return;

    final settings = AppSettingsStore(db);
    await WidgetBridge.pushSnapshot(db: db, settings: settings, now: () => now);
    try {
      await BackgroundSyncScheduler().triggerImmediateSync();
    } on Exception {
      // Ignored in tests or uninitialized background isolates.
    }
  } finally {
    await db.close();
  }
}

/// Runs one tap on the iPhone widget, in the engine `WidgetActionRunner.swift`
/// starts for it. The widget redraws after `widgetActionApplied`, so a slow
/// network does not hold the tick back; the engine ends after
/// `widgetActionFinished`.
Future<void> runIosWidgetAction(Uri uri) async {
  final db = AppDatabase(openAppDatabase());
  try {
    final now = systemNow();
    if (!await handleWidgetUri(uri, db: db, now: () => now)) return;
    final settings = AppSettingsStore(db);
    await WidgetBridge.pushSnapshot(db: db, settings: settings, now: () => now);
    await iosNative.invokeMethod<void>('widgetActionApplied');
    await SyncService(
      db: db,
      settings: settings,
      client: SyncClient(),
      now: systemNow,
    ).syncNow();
  } finally {
    await db.close();
    await iosNative.invokeMethod<void>('widgetActionFinished');
  }
}

/// Bridges Drift state to the home-screen widget via `home_widget`.
class WidgetBridge {
  static Future<void> initialize() async {
    if (isIOS) return; // Taps go through [runIosWidgetAction].
    await HomeWidget.registerInteractivityCallback(widgetBackgroundCallback);
  }

  static Future<void> pushSnapshot({
    required AppDatabase db,
    required AppSettingsStore settings,
    required DateTime Function() now,
  }) async {
    await TasksRepository(db: db, now: now).fillDefaultTicks();
    final cfg = await settings.load();
    final reminders = await db.getAllReminders();
    final habits = await db.getAllHabits();
    final entries = await db.getAllHabitEntries();

    WidgetSnapshot snapshotAt(DateTime at) => buildWidgetSnapshot(
      now: at,
      configured: cfg.serverUrl.isNotEmpty && cfg.hasToken,
      reminders: reminders,
      habits: habits,
      entries: [
        ...entries,
        ...defaultTicksForToday(habits: habits, entries: entries, now: at),
      ],
      lastSyncAtMs: cfg.lastSyncAt,
      wakeEnabled: cfg.wakeEnabled,
      wakeHabitId: cfg.wakeHabitId,
      wakeGoalTime: cfg.wake.goalFor(at),
      wakeGraceMinutes: cfg.wakeGraceMinutes,
      voiceNotes: cfg.voiceNotes,
    );

    if (isIOS) {
      await HomeWidget.setAppGroupId(
        (await iosNative.invokeMethod<String>('appGroup'))!,
      );
      final times = widgetTimelineTimes(
        now: now(),
        goalFor: cfg.wake.goalFor,
        graceMinutes: cfg.wakeGraceMinutes,
      );
      await HomeWidget.saveWidgetData<String>(
        widgetTimelineKey,
        jsonEncode([
          for (final at in times)
            {
              'at': at.millisecondsSinceEpoch,
              'snapshot': snapshotAt(at).toJson(),
            },
        ]),
      );
      await HomeWidget.updateWidget(iOSName: iosWidgetKind);
      return;
    }

    await HomeWidget.saveWidgetData<String>(
      widgetSnapshotKey,
      jsonEncode(snapshotAt(now()).toJson()),
    );
    final claude = ClaudeUsage.fromHabits(habits);
    await HomeWidget.saveWidgetData<String>(
      claudeSnapshotKey,
      claude == null ? null : jsonEncode(claude.widgetJson(now())),
    );
    for (final name in [
      qualifiedAndroidWidgetName,
      qualifiedAndroidClaudeWidgetName,
    ]) {
      await HomeWidget.updateWidget(qualifiedAndroidName: name);
    }
  }

  static Future<void> requestPinWidget([
    String name = qualifiedAndroidWidgetName,
  ]) async {
    if (isIOS) return;
    await HomeWidget.requestPinWidget(qualifiedAndroidName: name);
  }
}

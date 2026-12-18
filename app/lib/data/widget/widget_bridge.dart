import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../../core/clock.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/widget/widget_snapshot.dart';
import '../db/app_database.dart';
import '../repositories/tasks_repository.dart';
import '../settings/app_settings.dart';
import '../sync/background_sync.dart';

const String widgetSnapshotKey = 'tasks_snapshot';
const String androidWidgetName = 'TasksWidgetReceiver';

@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  if (uri == null) return;
  final db = AppDatabase(openAppDatabase());
  try {
    final now = systemNow();
    final repo = TasksRepository(db: db, now: () => now);
    final settings = AppSettingsStore(db);

    if (uri.host == 'complete') {
      final id = uri.queryParameters['id'];
      if (id != null && id.isNotEmpty) {
        final all = await db.getAllReminders();
        final target = all.where((r) => r.id == id).firstOrNull;
        if (target != null) {
          await repo.toggleComplete(target);
        }
      }
    } else if (uri.host == 'habit') {
      final id = uri.queryParameters['id'];
      if (id != null && id.isNotEmpty) {
        final todayStr = formatIsoDate(now);
        final entries = await db.getAllHabitEntries();
        final existing = entries
            .where((e) => e.date == todayStr && e.habitId == id)
            .firstOrNull;
        final nextVal = existing?.value == 'x' ? '' : 'x';
        await repo.setHabitValue(date: todayStr, habitId: id, value: nextVal);
      }
    } else if (uri.host == 'add') {
      final title = uri.queryParameters['title']?.trim() ?? '';
      if (title.isNotEmpty) {
        final dueDate = uri.queryParameters['due'];
        final remindTime = uri.queryParameters['time'];
        await repo.createReminder(
          title: title,
          dueDate: (dueDate != null && dueDate.isNotEmpty) ? dueDate : null,
          remindTime: (remindTime != null && remindTime.isNotEmpty)
              ? remindTime
              : null,
        );
      }
    } else if (uri.host == 'weight') {
      final id = uri.queryParameters['id'];
      final value = uri.queryParameters['value'];
      if (id != null && value != null && value.isNotEmpty) {
        await repo.setHabitValue(
          date: formatIsoDate(now),
          habitId: id,
          value: value,
        );
      }
    }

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

/// Bridges Drift state to Android Jetpack Glance via `home_widget`.
class WidgetBridge {
  static Future<void> initialize() async {
    await HomeWidget.registerInteractivityCallback(widgetBackgroundCallback);
  }

  static Future<void> pushSnapshot({
    required AppDatabase db,
    required AppSettingsStore settings,
    required DateTime Function() now,
  }) async {
    final cfg = await settings.load();
    final reminders = await db.getAllReminders();
    final habits = await db.getAllHabits();
    final entries = await db.getAllHabitEntries();

    final snapshot = buildWidgetSnapshot(
      now: now(),
      configured: cfg.serverUrl.isNotEmpty && cfg.hasToken,
      reminders: reminders,
      habits: habits,
      entries: entries,
      lastSyncAtMs: cfg.lastSyncAt,
    );

    await HomeWidget.saveWidgetData<String>(
      widgetSnapshotKey,
      jsonEncode(snapshot.toJson()),
    );
    await HomeWidget.updateWidget(androidName: androidWidgetName);
  }

  static Future<void> requestPinWidget() {
    return HomeWidget.requestPinWidget(androidName: androidWidgetName);
  }
}

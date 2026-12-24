import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../core/clock.dart';
import '../../core/platform.dart';
import '../../domain/notifications/alarm_plan.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/wake/wake_rules.dart';
import '../db/app_database.dart';
import '../repositories/tasks_repository.dart';
import '../settings/app_settings.dart';
import '../sync/background_sync.dart';
import '../widget/widget_bridge.dart';

const String reminderChannelId = 'tasks_reminders';
const String nudgeChannelId = 'tasks_nudges';
const String iosCategoryReminder = 'tasks_reminder';
const String iosCategoryBedtime = 'tasks_bedtime';
const String iosCategoryWake = 'tasks_wake';
const String iosCategoryWeight = 'tasks_weight';
const int eveningNudgeNotificationId = 900001;
const int morningWeightNotificationId = 900002;
const int bedtimeNotificationId = 900003;
const int wakeCheckinNotificationId = 900004;

const String actionDone = 'done';
const String actionSnooze1h = 'snooze_1h';
const String actionTomorrow = 'tomorrow';
const String actionWeightReply = 'weight_reply';
const String actionGoingToBed = 'going_to_bed';
const String actionSnooze15m = 'snooze_15m';
const String actionImUp = 'im_up';

@pragma('vm:entry-point')
Future<void> onBackgroundNotificationResponse(
  NotificationResponse details,
) async {
  WidgetsFlutterBinding.ensureInitialized();
  await handleNotificationAction(details);
}

/// Processes notification action buttons (Done, Snooze 1 h, Tomorrow, Weight reply).
Future<bool> handleNotificationAction(
  NotificationResponse details, {
  AppDatabase? db,
  DateTime Function()? now,
  Future<void> Function()? onPushWidget,
  Future<void> Function()? onQueueSync,
  Future<void> Function()? onRebuildAlarms,
}) async {
  final payload = details.payload;
  final actionId = details.actionId;
  if (actionId == null || actionId.isEmpty) return false;

  final ownsDb = db == null;
  final database = db ?? AppDatabase(openAppDatabase());
  final clock = now ?? systemNow;
  var changed = false;
  try {
    final current = clock();
    final repo = TasksRepository(db: database, now: () => current);

    if (actionId == actionImUp) {
      final wake = await AppSettingsStore(database).loadWakeSettings();
      final habits = await database.getAllHabits();
      if (isWakeFeatureActive(
        enabled: wake.enabled,
        wakeHabitId: wake.habitId,
        habits: habits,
      )) {
        final todayStr = formatIsoDate(current);
        final entries = await database.getAllHabitEntries();
        final existing = entries
            .where((e) => e.date == todayStr && e.habitId == wake.habitId)
            .firstOrNull;
        final currentlyDone = existing?.value == 'x';
        if (!currentlyDone &&
            canTickWakeHabit(
              now: current,
              day: current,
              goalTime: wake.goalTime,
              graceMinutes: wake.graceMinutes,
              currentlyDone: false,
            )) {
          await repo.setHabitValue(
            date: todayStr,
            habitId: wake.habitId!,
            value: 'x',
          );
          changed = true;
        }
      }
    } else if (actionId == actionSnooze15m) {
      try {
        await NotificationService().scheduleBedtimeSnooze(
          current.add(const Duration(minutes: 15)),
        );
      } on Object {
        // Ignored in unit tests without platform notification channel.
      }
      return false;
    } else if (actionId == actionGoingToBed) {
      return false;
    } else if (actionId == actionWeightReply && details.input != null) {
      final parsed = double.tryParse(details.input!.trim());
      if (parsed != null && parsed >= 0 && parsed <= 500) {
        final habits = await database.getAllHabits();
        final weightHabit = habits.where((h) => h.kind == 'number').firstOrNull;
        if (weightHabit != null) {
          await repo.setHabitValue(
            date: formatIsoDate(current),
            habitId: weightHabit.id,
            value: parsed.toStringAsFixed(2),
          );
          changed = true;
        }
      }
    } else if (payload != null && payload.startsWith('reminder:')) {
      final id = payload.substring('reminder:'.length);
      final all = await database.getAllReminders();
      final target = all.where((r) => r.id == id).firstOrNull;
      if (target != null) {
        if (actionId == actionDone) {
          if (target.completedAt == null) {
            await repo.updateReminder(
              target.copyWith(completedAt: current.millisecondsSinceEpoch),
            );
            changed = true;
          }
        } else if (actionId == actionSnooze1h) {
          final snoozed = current.add(const Duration(hours: 1));
          final hhmm =
              '${snoozed.hour.toString().padLeft(2, '0')}:${snoozed.minute.toString().padLeft(2, '0')}';
          await repo.updateReminder(
            target.copyWith(dueDate: formatIsoDate(snoozed), remindTime: hhmm),
          );
          changed = true;
        } else if (actionId == actionTomorrow) {
          final tmr = current.add(const Duration(days: 1));
          await repo.updateReminder(
            target.copyWith(dueDate: formatIsoDate(tmr)),
          );
          changed = true;
        }
      }
    }

    if (!changed) return false;

    final settings = AppSettingsStore(database);
    try {
      if (onPushWidget != null) {
        await onPushWidget();
      } else {
        await WidgetBridge.pushSnapshot(
          db: database,
          settings: settings,
          now: clock,
        );
      }
    } on Object {
      // Ignored in tests or isolates without HomeWidget channel.
    }

    try {
      if (onRebuildAlarms != null) {
        await onRebuildAlarms();
      } else {
        await NotificationService().rebuildAlarms(
          db: database,
          settingsStore: settings,
          now: clock,
        );
      }
    } on Object {
      // Ignored in tests or isolates without notification channel.
    }

    try {
      if (onQueueSync != null) {
        await onQueueSync();
      } else {
        await BackgroundSyncScheduler().triggerImmediateSync();
      }
    } on Object {
      // Ignore if workmanager is not initialized in background isolate.
    }
    return true;
  } finally {
    if (ownsDb) {
      await database.close();
    }
  }
}

/// Manages local reminder alarms, evening habit nudges, and morning weight prompts.
class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    const androidInit = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );
    final darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        DarwinNotificationCategory(
          iosCategoryReminder,
          actions: [
            DarwinNotificationAction.plain(actionDone, 'Done'),
            DarwinNotificationAction.plain(actionSnooze1h, 'Snooze 1 h'),
            DarwinNotificationAction.plain(actionTomorrow, 'Tomorrow'),
          ],
        ),
        DarwinNotificationCategory(
          iosCategoryBedtime,
          actions: [
            DarwinNotificationAction.plain(actionGoingToBed, 'Going to bed'),
            DarwinNotificationAction.plain(actionSnooze15m, 'Snooze 15 min'),
          ],
        ),
        DarwinNotificationCategory(
          iosCategoryWake,
          actions: [DarwinNotificationAction.plain(actionImUp, "I'm up")],
        ),
        DarwinNotificationCategory(
          iosCategoryWeight,
          actions: [
            DarwinNotificationAction.text(
              actionWeightReply,
              'Log weight',
              buttonTitle: 'Save',
              placeholder: 'Weight (kg)',
            ),
          ],
        ),
      ],
    );
    final initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );
    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: handleNotificationAction,
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationResponse,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();
    final iosPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    await iosPlugin?.requestPermissions(alert: true, badge: true, sound: true);
    _initialized = true;
  }

  /// Rebuilds all scheduled alarms from the current database and settings.
  Future<void> rebuildAlarms({
    required AppDatabase db,
    required AppSettingsStore settingsStore,
    required DateTime Function() now,
  }) async {
    await initialize();
    await _plugin.cancelAll();

    final cfg = await settingsStore.load();
    final reminders = await db.getAllReminders();
    final habits = await db.getAllHabits();
    final entries = await db.getAllHabitEntries();

    final plan = buildAlarmPlan(
      now: now(),
      reminders: reminders,
      habits: habits,
      entries: entries,
      defaultReminderTime: cfg.defaultReminderTime,
      eveningNudgeEnabled: cfg.eveningNudgeEnabled,
      eveningNudgeTime: cfg.eveningNudgeTime,
      morningWeightEnabled: cfg.morningWeightNudgeEnabled,
      morningWeightTime: cfg.morningWeightNudgeTime,
      wakeEnabled: cfg.wakeEnabled,
      wakeHabitId: cfg.wakeHabitId,
      wakeGoalTime: cfg.wakeGoalTime,
      wakeGraceMinutes: cfg.wakeGraceMinutes,
      wakeSleepMinutes: cfg.wakeSleepMinutes,
    );

    final effectivePlan = isIOS ? capAlarmPlanForIos(plan) : plan;

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final canExact = isIOS
        ? true
        : (await androidPlugin?.canScheduleExactNotifications() ?? true);
    if (!isIOS) {
      await db.setMeta('exact_alarms_denied', canExact ? '0' : '1');
    }
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    for (final alarm in effectivePlan.reminderAlarms) {
      final notifId = alarm.reminderId.hashCode & 0x7fffffff;
      await _plugin.zonedSchedule(
        notifId,
        alarm.title,
        'Due today',
        tz.TZDateTime.from(alarm.fireAt, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            reminderChannelId,
            'Reminders',
            channelDescription: 'Scheduled reminder notifications',
            importance: Importance.high,
            priority: Priority.high,
            actions: [
              AndroidNotificationAction(actionDone, 'Done'),
              AndroidNotificationAction(actionSnooze1h, 'Snooze 1 h'),
              AndroidNotificationAction(actionTomorrow, 'Tomorrow'),
            ],
          ),
          iOS: DarwinNotificationDetails(
            categoryIdentifier: iosCategoryReminder,
          ),
        ),
        payload: 'reminder:${alarm.reminderId}',
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }

    if (effectivePlan.eveningNudge != null) {
      await _plugin.zonedSchedule(
        eveningNudgeNotificationId,
        'Daily habits',
        effectivePlan.eveningNudge!.body,
        tz.TZDateTime.from(effectivePlan.eveningNudge!.fireAt, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            nudgeChannelId,
            'Habit nudges',
            channelDescription: 'Daily habit and weight reminders',
            importance: Importance.defaultImportance,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }

    if (effectivePlan.morningWeightAt != null) {
      await _plugin.zonedSchedule(
        morningWeightNotificationId,
        "Log today's weight",
        'Enter weight in kg',
        tz.TZDateTime.from(effectivePlan.morningWeightAt!, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            nudgeChannelId,
            'Habit nudges',
            channelDescription: 'Daily habit and weight reminders',
            importance: Importance.defaultImportance,
            actions: [
              AndroidNotificationAction(
                actionWeightReply,
                'Log weight',
                inputs: [AndroidNotificationActionInput(label: 'Weight (kg)')],
              ),
            ],
          ),
          iOS: DarwinNotificationDetails(categoryIdentifier: iosCategoryWeight),
        ),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }

    if (effectivePlan.bedtimeReminder != null) {
      await _plugin.zonedSchedule(
        bedtimeNotificationId,
        'Bedtime',
        effectivePlan.bedtimeReminder!.body,
        tz.TZDateTime.from(effectivePlan.bedtimeReminder!.fireAt, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            nudgeChannelId,
            'Habit nudges',
            channelDescription: 'Daily habit and weight reminders',
            importance: Importance.high,
            priority: Priority.high,
            actions: [
              AndroidNotificationAction(
                actionGoingToBed,
                'Going to bed',
                cancelNotification: true,
              ),
              AndroidNotificationAction(
                actionSnooze15m,
                'Snooze 15 min',
                cancelNotification: true,
              ),
            ],
          ),
          iOS: DarwinNotificationDetails(
            categoryIdentifier: iosCategoryBedtime,
          ),
        ),
        payload: 'wake:bedtime',
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }

    if (effectivePlan.wakeCheckin != null) {
      await _plugin.zonedSchedule(
        wakeCheckinNotificationId,
        'Wake up',
        'Time to get up',
        tz.TZDateTime.from(effectivePlan.wakeCheckin!.fireAt, tz.local),
        NotificationDetails(
          android: AndroidNotificationDetails(
            nudgeChannelId,
            'Habit nudges',
            channelDescription: 'Daily habit and weight reminders',
            importance: Importance.high,
            priority: Priority.high,
            timeoutAfter: effectivePlan.wakeCheckin!.timeoutAfterMs,
            actions: const [
              AndroidNotificationAction(
                actionImUp,
                "I'm up",
                cancelNotification: true,
              ),
            ],
          ),
          iOS: const DarwinNotificationDetails(
            categoryIdentifier: iosCategoryWake,
          ),
        ),
        payload: 'wake:${effectivePlan.wakeCheckin!.habitId}',
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  Future<void> scheduleBedtimeSnooze(DateTime fireAt) async {
    await initialize();
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final canExact =
        await androidPlugin?.canScheduleExactNotifications() ?? true;
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    await _plugin.zonedSchedule(
      bedtimeNotificationId,
      'Bedtime',
      'Bedtime in 30 min. Phone down soon.',
      tz.TZDateTime.from(fireAt, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          nudgeChannelId,
          'Habit nudges',
          channelDescription: 'Daily habit and weight reminders',
          importance: Importance.high,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(
              actionGoingToBed,
              'Going to bed',
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              actionSnooze15m,
              'Snooze 15 min',
              cancelNotification: true,
            ),
          ],
        ),
        iOS: DarwinNotificationDetails(categoryIdentifier: iosCategoryBedtime),
      ),
      payload: 'wake:bedtime',
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }
}

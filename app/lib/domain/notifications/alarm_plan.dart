import '../reminders/reminder_groups.dart';
import '../sync/models.dart';
import '../wake/wake_rules.dart';

/// Planned local notification for a reminder.
class PlannedReminderAlarm {
  const PlannedReminderAlarm({
    required this.reminderId,
    required this.title,
    required this.fireAt,
  });

  final String reminderId;
  final String title;
  final DateTime fireAt;
}

/// Planned evening habit nudge notification.
class PlannedHabitNudge {
  const PlannedHabitNudge({required this.fireAt, required this.body});

  final DateTime fireAt;
  final String body;
}

/// Planned bedtime reminder notification.
class PlannedBedtimeReminder {
  const PlannedBedtimeReminder({required this.fireAt, required this.body});

  final DateTime fireAt;
  final String body;
}

/// Planned morning "I'm up" wake-up check-in notification.
class PlannedWakeCheckin {
  const PlannedWakeCheckin({
    required this.fireAt,
    required this.timeoutAfterMs,
    required this.habitId,
  });

  final DateTime fireAt;
  final int timeoutAfterMs;
  final String habitId;
}

/// Complete alarm schedule computed from local reminders, habits, and settings.
class AlarmPlan {
  const AlarmPlan({
    required this.reminderAlarms,
    this.eveningNudge,
    this.morningWeightAt,
    this.bedtimeReminder,
    this.wakeCheckin,
  });

  final List<PlannedReminderAlarm> reminderAlarms;
  final PlannedHabitNudge? eveningNudge;
  final DateTime? morningWeightAt;
  final PlannedBedtimeReminder? bedtimeReminder;
  final PlannedWakeCheckin? wakeCheckin;
}

/// Builds the deterministic [AlarmPlan] relative to [now].
AlarmPlan buildAlarmPlan({
  required DateTime now,
  required List<Reminder> reminders,
  required List<Habit> habits,
  required List<HabitEntry> entries,
  required String defaultReminderTime,
  required bool eveningNudgeEnabled,
  required String eveningNudgeTime,
  required bool morningWeightEnabled,
  required String morningWeightTime,
  bool wakeEnabled = false,
  String? wakeHabitId,
  String wakeGoalTime = '06:30',
  int wakeGraceMinutes = 15,
  int wakeSleepMinutes = 480,
}) {
  final defaultHm = _parseHm(defaultReminderTime) ?? (9, 0);
  final alarms = <PlannedReminderAlarm>[];

  for (final r in reminders) {
    if (r.deleted || r.completedAt != null || r.dueDate == null) continue;
    final dateParts = r.dueDate!.split('-');
    if (dateParts.length != 3) continue;
    final y = int.tryParse(dateParts[0]);
    final m = int.tryParse(dateParts[1]);
    final d = int.tryParse(dateParts[2]);
    if (y == null || m == null || d == null) continue;

    final hm =
        (r.remindTime != null ? _parseHm(r.remindTime!) : null) ?? defaultHm;
    final fireAt = DateTime(y, m, d, hm.$1, hm.$2);
    if (fireAt.isAfter(now)) {
      alarms.add(
        PlannedReminderAlarm(reminderId: r.id, title: r.title, fireAt: fireAt),
      );
    }
  }
  alarms.sort((a, b) => a.fireAt.compareTo(b.fireAt));

  PlannedHabitNudge? nudge;
  if (eveningNudgeEnabled && habits.isNotEmpty) {
    final nudgeHm = _parseHm(eveningNudgeTime) ?? (21, 30);
    final todayFire = DateTime(
      now.year,
      now.month,
      now.day,
      nudgeHm.$1,
      nudgeHm.$2,
    );
    if (todayFire.isAfter(now)) {
      final todayStr = formatIsoDate(now);
      final weekdayCode = _weekdayCode(now.weekday);
      final entryByHabit = {
        for (final e in entries)
          if (e.date == todayStr) e.habitId: e.value,
      };
      final unticked = <String>[];
      for (final h in habits) {
        if (!h.active || h.skipWeekdays.contains(weekdayCode)) continue;
        final val = entryByHabit[h.id] ?? '';
        final done = h.kind == 'number' ? val.isNotEmpty : val == 'x';
        if (!done) unticked.add(h.name);
      }
      if (unticked.isNotEmpty) {
        nudge = PlannedHabitNudge(
          fireAt: todayFire,
          body: '${unticked.join(', ')} not ticked yet',
        );
      }
    }
  }

  DateTime? morningWeightAt;
  final hasNumberHabit = habits.any((h) => h.active && h.kind == 'number');
  if (morningWeightEnabled && hasNumberHabit) {
    final weightHm = _parseHm(morningWeightTime) ?? (8, 0);
    final todayStr = formatIsoDate(now);
    final weightHabit = habits.firstWhere(
      (h) => h.active && h.kind == 'number',
    );
    final loggedToday = entries.any(
      (e) =>
          e.date == todayStr &&
          e.habitId == weightHabit.id &&
          e.value.isNotEmpty,
    );
    final todayFire = DateTime(
      now.year,
      now.month,
      now.day,
      weightHm.$1,
      weightHm.$2,
    );
    if (todayFire.isAfter(now) && !loggedToday) {
      morningWeightAt = todayFire;
    } else {
      morningWeightAt = todayFire.add(const Duration(days: 1));
    }
  }

  PlannedBedtimeReminder? bedtimeReminder;
  PlannedWakeCheckin? wakeCheckin;
  if (isWakeFeatureActive(
    enabled: wakeEnabled,
    wakeHabitId: wakeHabitId,
    habits: habits,
  )) {
    final b = computeBedtime(
      goalTime: wakeGoalTime,
      sleepMinutes: wakeSleepMinutes,
    );
    var bedFire = DateTime(
      now.year,
      now.month,
      now.day,
      b.reminderHour,
      b.reminderMinute,
    );
    if (!bedFire.isAfter(now)) {
      bedFire = bedFire.add(const Duration(days: 1));
    }
    bedtimeReminder = PlannedBedtimeReminder(
      fireAt: bedFire,
      body: 'Bedtime in 30 min. Phone down soon.',
    );

    final (gh, gm) = parseHmOrDefault(wakeGoalTime);
    final todayStr = formatIsoDate(now);
    final wakeDoneToday = entries.any(
      (e) => e.date == todayStr && e.habitId == wakeHabitId && e.value == 'x',
    );
    var wakeFire = DateTime(now.year, now.month, now.day, gh, gm);
    if (!wakeFire.isAfter(now) || wakeDoneToday) {
      wakeFire = wakeFire.add(const Duration(days: 1));
    }
    // Android setTimeoutAfter(0) disables timeout; use >= 1000 ms for 0 grace.
    final timeoutMs = wakeGraceMinutes <= 0
        ? 1000
        : wakeGraceMinutes * 60 * 1000;
    wakeCheckin = PlannedWakeCheckin(
      fireAt: wakeFire,
      timeoutAfterMs: timeoutMs,
      habitId: wakeHabitId!,
    );
  }

  return AlarmPlan(
    reminderAlarms: alarms,
    eveningNudge: nudge,
    morningWeightAt: morningWeightAt,
    bedtimeReminder: bedtimeReminder,
    wakeCheckin: wakeCheckin,
  );
}

/// Caps [plan] to at most [maxCount] pending notifications for iOS (64-item OS limit),
/// keeping the daily standing notifications first and the soonest reminders after.
AlarmPlan capAlarmPlanForIos(AlarmPlan plan, {int maxCount = 60}) {
  var standing = 0;
  if (plan.eveningNudge != null) standing++;
  if (plan.morningWeightAt != null) standing++;
  if (plan.bedtimeReminder != null) standing++;
  if (plan.wakeCheckin != null) standing++;
  final remaining = (maxCount - standing).clamp(0, maxCount);
  final cappedReminders = plan.reminderAlarms.length <= remaining
      ? plan.reminderAlarms
      : plan.reminderAlarms.sublist(0, remaining);
  return AlarmPlan(
    reminderAlarms: cappedReminders,
    eveningNudge: plan.eveningNudge,
    morningWeightAt: plan.morningWeightAt,
    bedtimeReminder: plan.bedtimeReminder,
    wakeCheckin: plan.wakeCheckin,
  );
}

(int, int)? _parseHm(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return (h, m);
}

String _weekdayCode(int weekday) {
  const codes = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
  return codes[weekday - 1];
}

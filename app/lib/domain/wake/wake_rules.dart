import '../sync/models.dart';

/// Parses an `"HH:MM"` string into `(hour, minute)`, or `(6, 30)` if invalid.
(int, int) parseHmOrDefault(
  String hhmm, {
  int fallbackH = 6,
  int fallbackM = 30,
}) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return (fallbackH, fallbackM);
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return (fallbackH, fallbackM);
  }
  return (h, m);
}

/// Formats `(hour, minute)` as zero-padded `HH:MM`.
String formatHm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// True when the wake-up feature is enabled and points to an active check habit.
bool isWakeFeatureActive({
  required bool enabled,
  required String? wakeHabitId,
  required List<Habit> habits,
}) {
  if (!enabled || wakeHabitId == null || wakeHabitId.isEmpty) return false;
  return habits.any(
    (h) => h.id == wakeHabitId && h.active && h.kind == 'check',
  );
}

/// Returns the wake deadline (`goal + grace`) on [day].
DateTime wakeDeadlineForDay({
  required DateTime day,
  required String goalTime,
  required int graceMinutes,
}) {
  final (h, m) = parseHmOrDefault(goalTime);
  return DateTime(
    day.year,
    day.month,
    day.day,
    h,
    m,
  ).add(Duration(minutes: graceMinutes));
}

/// Returns whether ticking/unticking the wake habit for [day] is allowed at [now].
///
/// Unticking is always allowed. Ticking is allowed only strictly before
/// `goal + grace` on [day].
bool canTickWakeHabit({
  required DateTime now,
  required DateTime day,
  required String goalTime,
  required int graceMinutes,
  required bool currentlyDone,
}) {
  if (currentlyDone) return true;
  final deadline = wakeDeadlineForDay(
    day: day,
    goalTime: goalTime,
    graceMinutes: graceMinutes,
  );
  return now.isBefore(deadline);
}

/// Computes bedtime and its 30-minute-earlier reminder time (wrapping 24 h).
({int bedtimeHour, int bedtimeMinute, int reminderHour, int reminderMinute})
computeBedtime({required String goalTime, required int sleepMinutes}) {
  final (h, m) = parseHmOrDefault(goalTime);
  final goalTotal = h * 60 + m;
  final bedtimeTotal = ((goalTotal - sleepMinutes) % 1440 + 1440) % 1440;
  final reminderTotal = ((bedtimeTotal - 30) % 1440 + 1440) % 1440;
  return (
    bedtimeHour: bedtimeTotal ~/ 60,
    bedtimeMinute: bedtimeTotal % 60,
    reminderHour: reminderTotal ~/ 60,
    reminderMinute: reminderTotal % 60,
  );
}

/// True when the widget should show the morning "I'm up" button:
/// from 2 h before [goalTime] until `goal + grace`, while [wakeDone] is false.
bool isWidgetWakeWindow({
  required DateTime now,
  required String goalTime,
  required int graceMinutes,
  required bool wakeDone,
}) {
  if (wakeDone) return false;
  final (h, m) = parseHmOrDefault(goalTime);
  final goalDt = DateTime(now.year, now.month, now.day, h, m);
  final start = goalDt.subtract(const Duration(hours: 2));
  final end = goalDt.add(Duration(minutes: graceMinutes));
  return !now.isBefore(start) && now.isBefore(end);
}

/// Short refusal message shown when ticking the wake habit after the deadline.
String formatWakeDeadlineMessage({
  required String goalTime,
  required int graceMinutes,
}) {
  final (h, m) = parseHmOrDefault(goalTime);
  final deadline = DateTime(
    2000,
    1,
    1,
    h,
    m,
  ).add(Duration(minutes: graceMinutes));
  return 'Wake goal was ${formatHm(deadline.hour, deadline.minute)} today';
}

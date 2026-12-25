import 'package:intl/intl.dart';

import '../reminders/reminder_groups.dart';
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

/// A wake goal that moves in small steps to [targetTime] between two dates.
class WakeRamp {
  const WakeRamp({
    required this.targetTime,
    required this.from,
    required this.to,
  });

  final String targetTime;

  /// First and last day of the change (dates, time ignored).
  final DateTime from;
  final DateTime to;

  String encode() => '$targetTime,${formatIsoDate(from)},${formatIsoDate(to)}';

  /// Reads [encode]d text; null when empty or invalid.
  static WakeRamp? parse(String? raw) {
    final parts = (raw ?? '').split(',');
    if (parts.length != 3) return null;
    final from = DateTime.tryParse(parts[1]);
    final to = DateTime.tryParse(parts[2]);
    if (from == null || to == null || !to.isAfter(from)) return null;
    return WakeRamp(targetTime: parts[0], from: from, to: to);
  }
}

/// The wake goal for [day]: [startTime] without a [ramp] or before it, the
/// target after it, and in between a 5-minute step on the way there.
String wakeGoalForDay({
  required String startTime,
  required DateTime day,
  WakeRamp? ramp,
}) {
  if (ramp == null) return startTime;
  // UTC dates, so a daylight-saving change can't shift the day count.
  DateTime date(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  final passed = date(day).difference(date(ramp.from)).inDays;
  final length = date(ramp.to).difference(date(ramp.from)).inDays;
  if (passed <= 0) return startTime;
  if (passed >= length) return ramp.targetTime;

  final (sh, sm) = parseHmOrDefault(startTime);
  final (th, tm) = parseHmOrDefault(ramp.targetTime);
  final start = sh * 60 + sm;
  // Truncating division: always rounds toward the start goal.
  final moved = (th * 60 + tm - start) * passed ~/ (length * 5) * 5;
  final goal = start + moved;
  return formatHm(goal ~/ 60, goal % 60);
}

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

/// When the widget shows the morning "I'm up" button on [day]:
/// from 2 h before [goalTime] until `goal + grace`.
(DateTime, DateTime) widgetWakeWindow({
  required DateTime day,
  required String goalTime,
  required int graceMinutes,
}) {
  final (h, m) = parseHmOrDefault(goalTime);
  final goal = DateTime(day.year, day.month, day.day, h, m);
  return (
    goal.subtract(const Duration(hours: 2)),
    goal.add(Duration(minutes: graceMinutes)),
  );
}

/// True inside [widgetWakeWindow] while [wakeDone] is false.
bool isWidgetWakeWindow({
  required DateTime now,
  required String goalTime,
  required int graceMinutes,
  required bool wakeDone,
}) {
  if (wakeDone) return false;
  final (start, end) = widgetWakeWindow(
    day: now,
    goalTime: goalTime,
    graceMinutes: graceMinutes,
  );
  return !now.isBefore(start) && now.isBefore(end);
}

/// Short refusal message shown when ticking the wake habit after the deadline.
///
/// Names the day when it is not today.
String formatWakeDeadlineMessage({
  required String goalTime,
  required int graceMinutes,
  required DateTime day,
  required DateTime now,
}) {
  final (h, m) = parseHmOrDefault(goalTime);
  final deadline = DateTime(
    2000,
    1,
    1,
    h,
    m,
  ).add(Duration(minutes: graceMinutes));
  final time = formatHm(deadline.hour, deadline.minute);
  if (formatIsoDate(day) == formatIsoDate(now)) {
    return 'Wake goal was $time today';
  }
  return 'Wake goal for ${DateFormat('d MMM').format(day)} was $time';
}

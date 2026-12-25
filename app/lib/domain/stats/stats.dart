import '../reminders/reminder_groups.dart';
import '../sync/models.dart';

const _weekdayCodes = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

/// Heatmap cell for a single day in the current month.
class HeatmapCell {
  const HeatmapCell({
    required this.date,
    required this.weekday,
    required this.weekIndex,
    required this.state,
  });

  final DateTime date;
  final int weekday; // 1 (Mon) .. 7 (Sun)
  final int weekIndex; // 0-based column
  /// One of: done, missed, skip, open (today, not ticked yet), none (before
  /// the habit's first logged day), future.
  final String state;
}

enum _DayState { done, missed, skip, open, none, future }

/// Statistics for a single check habit.
class HabitStats {
  const HabitStats({
    required this.habit,
    required this.currentStreak,
    required this.bestStreak,
    required this.weekPct,
    required this.monthPct,
    required this.last30Pct,
    required this.heatmap,
    this.mostMissedWeekday,
  });

  final Habit habit;
  final int currentStreak;
  final int bestStreak;

  /// Null when there is no countable day in the period yet.
  final double? weekPct;
  final double? monthPct;
  final double? last30Pct;
  final List<HeatmapCell> heatmap;
  final String? mostMissedWeekday;
}

/// Single daily weight measurement with optional 7-day moving average.
class WeightPoint {
  const WeightPoint({
    required this.date,
    required this.value,
    required this.movingAvg7d,
  });

  final DateTime date;
  final double value;
  final double movingAvg7d;
}

/// Weight trend statistics over a chosen range.
class WeightStats {
  const WeightStats({
    required this.points,
    this.change7d,
    this.change30d,
    this.minValue,
    this.maxValue,
  });

  final List<WeightPoint> points;
  final double? change7d;
  final double? change30d;
  final double? minValue;
  final double? maxValue;
}

/// Weekly completed reminder count.
class WeeklyCount {
  const WeeklyCount({required this.weekStart, required this.count});

  final DateTime weekStart;
  final int count;
}

/// Reminder completion and timeliness statistics.
class ReminderStats {
  const ReminderStats({
    required this.completedPerWeek,
    this.onTimeRate,
    required this.overdueNow,
    this.medianDelayDays,
  });

  final List<WeeklyCount> completedPerWeek;
  final double? onTimeRate;
  final int overdueNow;
  final double? medianDelayDays;
}

/// Annual summary across habits, weight, reminders, and journal.
class YearInReviewStats {
  const YearInReviewStats({
    required this.year,
    required this.bestStreaks,
    this.habitStats = const [],
    this.weightStart,
    this.weightEnd,
    required this.remindersDone,
    required this.journalDays,
  });

  final int year;
  final Map<String, int> bestStreaks;
  final List<HabitStats> habitStats;
  final double? weightStart;
  final double? weightEnd;
  final int remindersDone;
  final int journalDays;
}

/// Returns the default review year: previous year in January, current year Feb-Dec.
int defaultReviewYear(DateTime now) => now.month == 1 ? now.year - 1 : now.year;

/// Returns the earliest year with any habit, journal, or completed reminder data,
/// falling back to [now.year] when no data exists.
int earliestDataYear({
  required DateTime now,
  required List<HabitEntry> entries,
  required List<JournalEntry> journalEntries,
  required List<Reminder> reminders,
}) {
  int? earliest;
  void consider(int? y) {
    if (y == null) return;
    if (earliest == null || y < earliest!) earliest = y;
  }

  for (final e in entries) {
    if (e.date.length >= 4) {
      consider(int.tryParse(e.date.substring(0, 4)));
    }
  }
  for (final j in journalEntries) {
    if (!j.deleted && j.date.length >= 4) {
      consider(int.tryParse(j.date.substring(0, 4)));
    }
  }
  for (final r in reminders) {
    if (!r.deleted && r.completedAt != null) {
      consider(DateTime.fromMillisecondsSinceEpoch(r.completedAt!).year);
    }
  }
  return earliest ?? now.year;
}

/// Computes per-habit streaks, completion percentages, heatmaps, and most missed weekday.
///
/// [todayIsOver] counts an unticked last day as missed instead of open.
List<HabitStats> computeHabitStats({
  required List<Habit> habits,
  required List<HabitEntry> entries,
  required DateTime now,
  bool todayIsOver = false,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final weekStart = today.subtract(Duration(days: today.weekday - 1));
  final monthStart = DateTime(today.year, today.month, 1);
  final last30Start = today.subtract(const Duration(days: 29));

  final checkHabits =
      habits.where((h) => h.active && h.kind == 'check').toList()
        ..sort((a, b) => a.position.compareTo(b.position));

  final byHabitDate = <String, Map<String, String>>{};
  final firstDateByHabit = <String, DateTime>{};
  for (final e in entries) {
    byHabitDate.putIfAbsent(e.habitId, () => {})[e.date] = e.value;
    final dt = DateTime.tryParse(e.date);
    if (dt == null) continue;
    final day = DateTime(dt.year, dt.month, dt.day);
    final prev = firstDateByHabit[e.habitId];
    if (prev == null || day.isBefore(prev)) firstDateByHabit[e.habitId] = day;
  }

  final out = <HabitStats>[];
  for (final h in checkHabits) {
    final map = byHabitDate[h.id] ?? const {};
    // A habit is tracked from its first logged day; earlier days are unknown,
    // not missed.
    final start = firstDateByHabit[h.id];

    _DayState classify(DateTime d) {
      if (d.isAfter(today)) return _DayState.future;
      if (start == null || d.isBefore(start)) return _DayState.none;
      final val = map[formatIsoDate(d)] ?? '';
      // A tick always counts, even on a skip weekday.
      if (val == 'x') return _DayState.done;
      if (val == '-' || h.skipWeekdays.contains(_weekdayCodes[d.weekday - 1])) {
        return _DayState.skip;
      }
      // Today is still open until it is ticked.
      if (d == today && !todayIsOver) return _DayState.open;
      return _DayState.missed;
    }

    var bestStreak = 0;
    var runningStreak = 0;
    var weekDone = 0, weekTotal = 0;
    var monthDone = 0, monthTotal = 0;
    var last30Done = 0, last30Total = 0;
    final missedByWeekday = <String, int>{};

    if (start != null) {
      for (
        var d = start;
        !d.isAfter(today);
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        final state = classify(d);
        if (state != _DayState.done && state != _DayState.missed) continue;
        final isDone = state == _DayState.done;
        if (isDone) {
          runningStreak++;
          if (runningStreak > bestStreak) bestStreak = runningStreak;
        } else {
          runningStreak = 0;
          final code = _weekdayCodes[d.weekday - 1];
          missedByWeekday[code] = (missedByWeekday[code] ?? 0) + 1;
        }
        if (!d.isBefore(weekStart)) {
          weekTotal++;
          if (isDone) weekDone++;
        }
        if (!d.isBefore(monthStart)) {
          monthTotal++;
          if (isDone) monthDone++;
        }
        if (!d.isBefore(last30Start)) {
          last30Total++;
          if (isDone) last30Done++;
        }
      }
    }

    var currentStreak = 0;
    if (start != null) {
      for (
        var d = today;
        !d.isBefore(start);
        d = DateTime(d.year, d.month, d.day - 1)
      ) {
        final state = classify(d);
        if (state == _DayState.done) {
          currentStreak++;
        } else if (state == _DayState.missed) {
          break;
        }
      }
    }

    String? mostMissed;
    var maxMissed = 0;
    for (final code in _weekdayCodes) {
      final c = missedByWeekday[code] ?? 0;
      if (c > maxMissed) {
        maxMissed = c;
        mostMissed = code;
      }
    }

    // Current-month heatmap: weeks as columns, weekdays as rows.
    final daysInMonth = DateTime(today.year, today.month + 1, 0).day;
    final firstWeekdayOffset = monthStart.weekday - 1; // 0 = Mon
    final heatmap = <HeatmapCell>[
      for (var day = 1; day <= daysInMonth; day++)
        HeatmapCell(
          date: DateTime(today.year, today.month, day),
          weekday: DateTime(today.year, today.month, day).weekday,
          weekIndex: (firstWeekdayOffset + day - 1) ~/ 7,
          state: classify(DateTime(today.year, today.month, day)).name,
        ),
    ];

    out.add(
      HabitStats(
        habit: h,
        currentStreak: currentStreak,
        bestStreak: bestStreak,
        weekPct: weekTotal == 0 ? null : weekDone / weekTotal,
        monthPct: monthTotal == 0 ? null : monthDone / monthTotal,
        last30Pct: last30Total == 0 ? null : last30Done / last30Total,
        heatmap: heatmap,
        mostMissedWeekday: mostMissed,
      ),
    );
  }
  return out;
}

/// Computes weight trend points, 7-day moving average, deltas, and min/max.
WeightStats computeWeightStats({
  required String habitId,
  required List<HabitEntry> entries,
  required int rangeDays,
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final start = today.subtract(Duration(days: rangeDays - 1));

  final allByDate = <DateTime, double>{};
  for (final e in entries) {
    if (e.habitId != habitId || e.value.isEmpty) continue;
    final dt = DateTime.tryParse(e.date);
    final v = double.tryParse(e.value);
    if (dt != null && v != null) {
      allByDate[DateTime(dt.year, dt.month, dt.day)] = v;
    }
  }

  final sortedDates = allByDate.keys.toList()..sort();
  final points = <WeightPoint>[];
  double? minV, maxV;

  for (final d in sortedDates) {
    if (d.isBefore(start) || d.isAfter(today)) continue;
    final v = allByDate[d]!;
    if (minV == null || v < minV) minV = v;
    if (maxV == null || v > maxV) maxV = v;

    // 7-day trailing average across actual recorded values.
    final winStart = d.subtract(const Duration(days: 6));
    var sum = 0.0;
    var count = 0;
    for (final k in sortedDates) {
      if (!k.isBefore(winStart) && !k.isAfter(d)) {
        sum += allByDate[k]!;
        count++;
      }
    }
    points.add(WeightPoint(date: d, value: v, movingAvg7d: sum / count));
  }

  double? deltaFor(int daysAgo) {
    if (points.isEmpty) return null;
    final latest = points.last;
    final target = today.subtract(Duration(days: daysAgo));
    final prev = allByDate[target];
    if (prev == null) return null;
    return latest.value - prev;
  }

  return WeightStats(
    points: points,
    change7d: deltaFor(7),
    change30d: deltaFor(30),
    minValue: minV,
    maxValue: maxV,
  );
}

/// Computes reminder completion per week (last 8 weeks), on-time rate, overdue, and median delay.
ReminderStats computeReminderStats({
  required List<Reminder> reminders,
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final todayStr = formatIsoDate(today);
  final currentWeekStart = today.subtract(Duration(days: today.weekday - 1));
  final weekStarts = [
    for (var i = 7; i >= 0; i--)
      currentWeekStart.subtract(Duration(days: i * 7)),
  ];
  final weekCounts = List<int>.filled(8, 0);

  var overdueNow = 0;
  var datedDone = 0;
  var onTimeDone = 0;
  final delays = <int>[];

  for (final r in reminders) {
    if (r.deleted) continue;
    if (r.completedAt == null) {
      if (r.dueDate != null &&
          r.dueDate!.isNotEmpty &&
          r.dueDate!.compareTo(todayStr) < 0) {
        overdueNow++;
      }
      continue;
    }

    final comp = DateTime.fromMillisecondsSinceEpoch(r.completedAt!);
    final compDay = DateTime(comp.year, comp.month, comp.day);
    final compWeek = compDay.subtract(Duration(days: compDay.weekday - 1));
    for (var i = 0; i < 8; i++) {
      if (compWeek == weekStarts[i]) {
        weekCounts[i]++;
        break;
      }
    }

    if (r.dueDate != null && r.dueDate!.isNotEmpty) {
      final due = DateTime.tryParse(r.dueDate!);
      if (due != null) {
        datedDone++;
        final dueDay = DateTime(due.year, due.month, due.day);
        final delay = compDay.difference(dueDay).inDays;
        if (delay <= 0) {
          onTimeDone++;
        } else {
          delays.add(delay);
        }
      }
    }
  }

  double? medianDelay;
  if (delays.isNotEmpty) {
    delays.sort();
    final mid = delays.length ~/ 2;
    medianDelay = delays.length.isOdd
        ? delays[mid].toDouble()
        : (delays[mid - 1] + delays[mid]) / 2.0;
  }

  return ReminderStats(
    completedPerWeek: [
      for (var i = 0; i < 8; i++)
        WeeklyCount(weekStart: weekStarts[i], count: weekCounts[i]),
    ],
    onTimeRate: datedDone == 0 ? null : onTimeDone / datedDone,
    overdueNow: overdueNow,
    medianDelayDays: medianDelay,
  );
}

/// Whole-number step for the weekly chart's axis: about four labels.
int reminderAxisInterval(List<WeeklyCount> weeks) {
  final most = weeks.fold(0, (m, w) => w.count > m ? w.count : m);
  return most <= 4 ? 1 : (most / 4).ceil();
}

/// Computes the Year in Review summary for [year].
YearInReviewStats computeYearInReview({
  required int year,
  required DateTime now,
  required List<Habit> habits,
  required List<HabitEntry> entries,
  required List<Reminder> reminders,
  int journalDays = 0,
}) {
  final reviewEnd = year == now.year
      ? DateTime(now.year, now.month, now.day)
      : DateTime(year, 12, 31);
  final yearEntries = entries
      .where((e) => e.date.startsWith('$year-'))
      .toList();
  final hStats = computeHabitStats(
    habits: habits,
    entries: yearEntries,
    now: reviewEnd,
    todayIsOver: year < now.year,
  );
  final bestStreaks = <String, int>{
    for (final s in hStats) s.habit.name: s.bestStreak,
  };

  final weightHabit = habits.where((h) => h.kind == 'number').firstOrNull;
  double? wStart, wEnd;
  if (weightHabit != null) {
    final wEntries =
        yearEntries
            .where((e) => e.habitId == weightHabit.id && e.value.isNotEmpty)
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (wEntries.isNotEmpty) {
      wStart = double.tryParse(wEntries.first.value);
      wEnd = double.tryParse(wEntries.last.value);
    }
  }

  final remindersDone = reminders.where((r) {
    if (r.deleted || r.completedAt == null) return false;
    final dt = DateTime.fromMillisecondsSinceEpoch(r.completedAt!);
    return dt.year == year;
  }).length;

  return YearInReviewStats(
    year: year,
    bestStreaks: bestStreaks,
    habitStats: hStats,
    weightStart: wStart,
    weightEnd: wEnd,
    remindersDone: remindersDone,
    journalDays: journalDays,
  );
}

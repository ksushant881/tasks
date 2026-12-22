import 'package:tasks/domain/stats/stats.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 22, 14, 0); // Tuesday

  test('habit streaks ignore skip_weekdays and "-" entries, exclude number', () {
    const habits = [
      Habit(
        id: 'gym',
        name: 'Gym',
        kind: 'check',
        position: 0,
        skipWeekdays: ['TUE'],
        updatedAt: 1,
      ),
      Habit(
        id: 'weight-kg',
        name: 'Weight (kg)',
        kind: 'number',
        position: 1,
        updatedAt: 1,
      ),
    ];

    // 2026-12-22 is Tuesday (skip), 21 Mon (x), 20 Sun (x), 19 Sat (-), 18 Fri (x), 17 Thu (missed), 16 Wed (x), 15 Tue (skip), 14 Mon (x)
    const entries = [
      HabitEntry(date: '2026-12-21', habitId: 'gym', value: 'x', updatedAt: 1),
      HabitEntry(date: '2026-12-20', habitId: 'gym', value: 'x', updatedAt: 1),
      HabitEntry(date: '2026-12-19', habitId: 'gym', value: '-', updatedAt: 1),
      HabitEntry(date: '2026-12-18', habitId: 'gym', value: 'x', updatedAt: 1),
      HabitEntry(date: '2026-12-16', habitId: 'gym', value: 'x', updatedAt: 1),
      HabitEntry(date: '2026-12-14', habitId: 'gym', value: 'x', updatedAt: 1),
      HabitEntry(
        date: '2026-12-22',
        habitId: 'weight-kg',
        value: '71.4',
        updatedAt: 1,
      ),
    ];

    final stats = computeHabitStats(habits: habits, entries: entries, now: now);
    expect(stats.length, equals(1)); // weight excluded
    final gym = stats.first;
    // Current streak: Mon 21, Sun 20, (Sat 19 '-'), Fri 18 = 3
    expect(gym.currentStreak, equals(3));
    expect(gym.bestStreak, equals(3));
    expect(gym.mostMissedWeekday, equals('THU'));
    // This week (Mon 21, Tue 22 skip): 1/1 = 100%
    expect(gym.weekPct, closeTo(1.0, 0.001));
  });

  test('weight stats compute 7-day moving average with gaps and deltas', () {
    const entries = [
      HabitEntry(
        date: '2026-11-22',
        habitId: 'weight-kg',
        value: '73.0',
        updatedAt: 1,
      ),
      HabitEntry(
        date: '2026-12-15',
        habitId: 'weight-kg',
        value: '72.0',
        updatedAt: 1,
      ),
      // 16..20 missing (gap)
      HabitEntry(
        date: '2026-12-21',
        habitId: 'weight-kg',
        value: '71.5',
        updatedAt: 1,
      ),
      HabitEntry(
        date: '2026-12-22',
        habitId: 'weight-kg',
        value: '71.0',
        updatedAt: 1,
      ),
    ];

    final w = computeWeightStats(
      habitId: 'weight-kg',
      entries: entries,
      rangeDays: 30,
      now: now,
    );
    expect(w.minValue, equals(71.0));
    expect(w.maxValue, equals(72.0));
    expect(w.change7d, closeTo(-1.0, 0.001));
    expect(w.change30d, closeTo(-2.0, 0.001));
    expect(w.points.length, equals(3));
    // On 2026-12-22, trailing 7 days (16..22) has 71.5 and 71.0 -> avg 71.25
    expect(w.points.last.movingAvg7d, closeTo(71.25, 0.001));
  });

  test('reminder stats compute on-time rate, overdue, median delay, 8 weeks', () {
    int ms(DateTime d) => d.millisecondsSinceEpoch;
    final reminders = [
      // On time
      Reminder(
        id: '1',
        title: 'A',
        dueDate: '2026-12-20',
        completedAt: ms(DateTime(2026, 12, 20, 10)),
        updatedAt: 1,
      ),
      // Late by 2 days
      Reminder(
        id: '2',
        title: 'B',
        dueDate: '2026-12-18',
        completedAt: ms(DateTime(2026, 12, 20, 10)),
        updatedAt: 1,
      ),
      // Late by 4 days
      Reminder(
        id: '3',
        title: 'C',
        dueDate: '2026-12-10',
        completedAt: ms(DateTime(2026, 12, 14, 10)),
        updatedAt: 1,
      ),
      // Overdue now
      const Reminder(
        id: '4',
        title: 'D',
        dueDate: '2026-12-21',
        updatedAt: 1,
      ),
    ];

    final rStats = computeReminderStats(reminders: reminders, now: now);
    expect(rStats.onTimeRate, closeTo(1.0 / 3.0, 0.001));
    expect(rStats.overdueNow, equals(1));
    // Delays for late ones: [2, 4] -> median = 3.0
    expect(rStats.medianDelayDays, closeTo(3.0, 0.001));
    expect(rStats.completedPerWeek.length, equals(8));
    expect(rStats.completedPerWeek[6].count, equals(3)); // week of Dec 14..20
  });
}

import 'package:tasks/domain/stats/stats.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 22, 14, 0); // Tuesday

  test(
    'habit streaks ignore skip_weekdays and "-" entries, exclude number',
    () {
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
        HabitEntry(
          date: '2026-12-21',
          habitId: 'gym',
          value: 'x',
          updatedAt: 1,
        ),
        HabitEntry(
          date: '2026-12-20',
          habitId: 'gym',
          value: 'x',
          updatedAt: 1,
        ),
        HabitEntry(
          date: '2026-12-19',
          habitId: 'gym',
          value: '-',
          updatedAt: 1,
        ),
        HabitEntry(
          date: '2026-12-18',
          habitId: 'gym',
          value: 'x',
          updatedAt: 1,
        ),
        HabitEntry(
          date: '2026-12-16',
          habitId: 'gym',
          value: 'x',
          updatedAt: 1,
        ),
        HabitEntry(
          date: '2026-12-14',
          habitId: 'gym',
          value: 'x',
          updatedAt: 1,
        ),
        HabitEntry(
          date: '2026-12-22',
          habitId: 'weight-kg',
          value: '71.4',
          updatedAt: 1,
        ),
      ];

      final stats = computeHabitStats(
        habits: habits,
        entries: entries,
        now: now,
      );
      expect(stats.length, equals(1)); // weight excluded
      final gym = stats.first;
      // Current streak: Mon 21, Sun 20, (Sat 19 '-'), Fri 18 = 3
      expect(gym.currentStreak, equals(3));
      expect(gym.bestStreak, equals(3));
      expect(gym.mostMissedWeekday, equals('THU'));
      // This week (Mon 21, Tue 22 skip): 1/1 = 100%
      expect(gym.weekPct, closeTo(1.0, 0.001));
    },
  );

  const reading = Habit(
    id: 'reading',
    name: 'Reading',
    kind: 'check',
    position: 0,
    updatedAt: 1,
  );
  const gymTueSkip = Habit(
    id: 'gym',
    name: 'Gym',
    kind: 'check',
    position: 0,
    skipWeekdays: ['TUE'],
    updatedAt: 1,
  );

  HabitEntry tick(String habitId, String date, [String value = 'x']) =>
      HabitEntry(date: date, habitId: habitId, value: value, updatedAt: 1);

  test('days before a habit\'s first entry are neither missed nor counted', () {
    // Log starts Sat 2026-12-12 and every day since is done; today not ticked yet.
    final entries = [
      for (var d = 12; d <= 21; d++) tick('reading', '2026-12-$d'),
    ];
    final s = computeHabitStats(
      habits: const [reading],
      entries: entries,
      now: now,
    ).single;
    expect(s.monthPct, closeTo(1.0, 0.001));
    expect(s.last30Pct, closeTo(1.0, 0.001));
    expect(s.mostMissedWeekday, isNull);
    final dec5 = s.heatmap.firstWhere((c) => c.date.day == 5);
    expect(dec5.state, equals('none'));
  });

  test('a habit with no entries has no percentages', () {
    final s = computeHabitStats(
      habits: const [reading],
      entries: const [],
      now: now,
    ).single;
    expect(s.weekPct, isNull);
    expect(s.monthPct, isNull);
    expect(s.last30Pct, isNull);
    expect(s.currentStreak, equals(0));
  });

  test('today counts only once it is ticked', () {
    final open = computeHabitStats(
      habits: const [reading],
      entries: [tick('reading', '2026-12-20'), tick('reading', '2026-12-21')],
      now: now,
    ).single;
    // Mon 21 done, Tue 22 (today) still open: 1 of 1, not 1 of 2.
    expect(open.weekPct, closeTo(1.0, 0.001));
    expect(open.currentStreak, equals(2));
    expect(open.heatmap.firstWhere((c) => c.date.day == 22).state, 'open');

    final done = computeHabitStats(
      habits: const [reading],
      entries: [
        tick('reading', '2026-12-20'),
        tick('reading', '2026-12-21'),
        tick('reading', '2026-12-22'),
      ],
      now: now,
    ).single;
    expect(done.weekPct, closeTo(1.0, 0.001));
    expect(done.currentStreak, equals(3));
    expect(done.heatmap.firstWhere((c) => c.date.day == 22).state, 'done');
  });

  test(
    'a tick on a skip weekday counts as done, and % agrees with heatmap',
    () {
      // Sun 20 done, Mon 21 missed, Tue 22 is a skip day but ticked.
      final s = computeHabitStats(
        habits: const [gymTueSkip],
        entries: [tick('gym', '2026-12-20'), tick('gym', '2026-12-22')],
        now: now,
      ).single;
      expect(s.weekPct, closeTo(0.5, 0.001));
      expect(s.currentStreak, equals(1));
      expect(s.heatmap.firstWhere((c) => c.date.day == 22).state, 'done');
      // Before the first logged day (Sun 20): unknown, not skip or missed.
      expect(s.heatmap.firstWhere((c) => c.date.day == 15).state, 'none');
    },
  );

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

  test(
    'reminder stats compute on-time rate, overdue, median delay, 8 weeks',
    () {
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
    },
  );

  test('defaultReviewYear returns previous year in January only', () {
    expect(defaultReviewYear(DateTime(2026, 12, 31, 23, 59)), equals(2026));
    expect(defaultReviewYear(DateTime(2027, 1, 1, 0, 0)), equals(2026));
    expect(defaultReviewYear(DateTime(2027, 1, 31, 23, 59)), equals(2026));
    expect(defaultReviewYear(DateTime(2027, 2, 1, 0, 0)), equals(2027));
  });

  test('earliestDataYear finds minimum year across non-deleted data', () {
    final jan2027 = DateTime(2027, 1, 1);
    expect(
      earliestDataYear(
        now: jan2027,
        entries: const [],
        journalEntries: const [],
        reminders: const [],
      ),
      equals(2027),
    );

    const deletedJournal = JournalEntry(
      id: 'j-del',
      kind: 'journal',
      date: '2020-05-01',
      createdAt: 1,
      deleted: true,
      updatedAt: 1,
    );
    const activeJournal = JournalEntry(
      id: 'j-ok',
      kind: 'good_thing',
      date: '2025-03-10',
      createdAt: 1,
      updatedAt: 1,
    );
    final completedReminder = Reminder(
      id: 'r-done',
      title: 'Old task',
      completedAt: DateTime(2024, 11, 2, 9).millisecondsSinceEpoch,
      updatedAt: 1,
    );
    const habitEntry = HabitEntry(
      date: '2026-01-05',
      habitId: 'reading',
      value: 'x',
      updatedAt: 1,
    );

    expect(
      earliestDataYear(
        now: jan2027,
        entries: const [habitEntry],
        journalEntries: [deletedJournal, activeJournal],
        reminders: [completedReminder],
      ),
      equals(2024),
    );
  });

  test(
    'computeYearInReview uses today for current year and Dec 31 for past year',
    () {
      final dec24 = DateTime(2026, 12, 24, 10, 0);
      final entries = [
        for (var d = 1; d <= 24; d++)
          HabitEntry(
            date: '2026-12-${d.toString().padLeft(2, '0')}',
            habitId: 'reading',
            value: 'x',
            updatedAt: 1,
          ),
        // Past year 2025 ticked Dec 1..29, missed Dec 30
        for (var d = 1; d <= 29; d++)
          HabitEntry(
            date: '2025-12-${d.toString().padLeft(2, '0')}',
            habitId: 'reading',
            value: 'x',
            updatedAt: 1,
          ),
      ];

      final currentReview = computeYearInReview(
        year: 2026,
        now: dec24,
        habits: const [reading],
        entries: entries,
        reminders: const [],
      );
      expect(currentReview.habitStats, hasLength(1));
      expect(currentReview.habitStats.first.currentStreak, equals(24));
      expect(currentReview.habitStats.first.monthPct, closeTo(1.0, 0.001));

      final pastReview = computeYearInReview(
        year: 2025,
        now: dec24,
        habits: const [reading],
        entries: entries,
        reminders: const [],
      );
      // 2025-12-30 was missed, so currentStreak at 2025-12-31 is 0.
      expect(pastReview.habitStats.first.currentStreak, equals(0));
      expect(pastReview.habitStats.first.bestStreak, equals(29));
      // Both 30 and 31 Dec count as missed: 29 of 31 days.
      expect(pastReview.habitStats.first.monthPct, closeTo(29 / 31, 0.001));
    },
  );

  test('reminder chart axis steps are whole numbers', () {
    int step(List<int> counts) => reminderAxisInterval([
      for (final c in counts) WeeklyCount(weekStart: DateTime(2026), count: c),
    ]);
    expect(step([]), 1);
    expect(step([0, 1]), 1);
    expect(step([4]), 1);
    expect(step([5, 2]), 2);
    expect(step([21]), 6);
  });
}

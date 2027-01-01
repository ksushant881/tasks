import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/domain/widget/widget_snapshot.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 18, 14, 0); // Friday

  test('builds widget snapshot with habits, overdue, today, and tomorrow', () {
    final snap = buildWidgetSnapshot(
      now: now,
      configured: true,
      reminders: const [
        Reminder(
          id: 'r1',
          title: 'Pay electricity bill',
          dueDate: '2026-12-17',
          updatedAt: 100,
        ),
        Reminder(
          id: 'r2',
          title: 'Call bank',
          dueDate: '2026-12-18',
          remindTime: '17:00',
          updatedAt: 100,
        ),
        Reminder(id: 'r4', title: 'Buy milk', updatedAt: 100),
        Reminder(id: 'r5', title: 'Learn piano', someday: true, updatedAt: 100),
        Reminder(
          id: 'r3',
          title: 'Weekly review',
          dueDate: '2026-12-19',
          updatedAt: 100,
        ),
      ],
      habits: const [
        Habit(
          id: 'gym',
          name: 'Gym',
          kind: 'check',
          position: 0,
          updatedAt: 100,
        ),
        Habit(
          id: 'weight-kg',
          name: 'Weight (kg)',
          kind: 'number',
          position: 1,
          updatedAt: 100,
        ),
      ],
      entries: const [
        HabitEntry(
          date: '2026-12-18',
          habitId: 'gym',
          value: 'x',
          updatedAt: 100,
        ),
        HabitEntry(
          date: '2026-12-18',
          habitId: 'weight-kg',
          value: '71.45',
          updatedAt: 100,
        ),
      ],
    );

    expect(snap.dateLabel, equals('Friday, 18 Dec'));
    expect(snap.habitsDone, equals(2));
    expect(snap.habitsTotal, equals(2));
    expect(snap.allHabitsDone, isTrue);
    expect(snap.summaryLabel, equals('3 left · 1 overdue'));
    expect(
      snap.reminders.map((r) => r.badge),
      equals(['Overdue', '17:00', 'No date', 'Sat']),
    );
    expect(snap.habits[1].displayValue, equals('71.5'));
  });

  test('newest reminders come first, tomorrow stays last', () {
    final snap = buildWidgetSnapshot(
      now: now,
      configured: true,
      reminders: const [
        Reminder(
          id: 'old',
          title: 'Pay electricity bill',
          dueDate: '2026-12-10',
          updatedAt: 100,
        ),
        Reminder(
          id: 'today',
          title: 'Call bank',
          dueDate: '2026-12-18',
          updatedAt: 200,
        ),
        Reminder(
          id: 'late',
          title: 'Return book',
          dueDate: '2026-12-17',
          updatedAt: 300,
        ),
        Reminder(id: 'new', title: 'Buy milk', updatedAt: 400),
        Reminder(
          id: 'tomorrow',
          title: 'Weekly review',
          dueDate: '2026-12-19',
          updatedAt: 500,
        ),
      ],
      habits: const [],
      entries: const [],
    );
    expect(
      snap.reminders.map((r) => r.id),
      equals(['new', 'late', 'today', 'old', 'tomorrow']),
    );
    expect(snap.reminders[1].overdue, isTrue);
  });

  test('flags stale sync older than 1 day with singular/plural', () {
    final twoDaysAgo = now
        .subtract(const Duration(days: 2, hours: 1))
        .millisecondsSinceEpoch;
    final snap = buildWidgetSnapshot(
      now: now,
      configured: true,
      reminders: const [],
      habits: const [],
      entries: const [],
      lastSyncAtMs: twoDaysAgo,
    );
    expect(snap.staleLabel, equals('Synced 2 days ago'));
  });

  test('widget snapshot shows wake button only in [goal-2h, goal+grace) while undone', () {
    const wakeHabit = Habit(
      id: 'wake-up',
      name: 'Wake up',
      kind: 'check',
      position: 0,
      updatedAt: 100,
    );

    WidgetSnapshot snapAt(DateTime t, {bool done = false}) =>
        buildWidgetSnapshot(
          now: t,
          configured: true,
          reminders: const [],
          habits: const [wakeHabit],
          entries: done
              ? const [
                  HabitEntry(
                    date: '2026-12-24',
                    habitId: 'wake-up',
                    value: 'x',
                    updatedAt: 100,
                  ),
                ]
              : const [],
          wakeEnabled: true,
          wakeHabitId: 'wake-up',
          wakeGoalTime: '06:30',
          wakeGraceMinutes: 15,
        );

    expect(snapAt(DateTime(2026, 12, 24, 4, 29)).showWakeButton, isFalse);
    final inWin = snapAt(DateTime(2026, 12, 24, 4, 30));
    expect(inWin.showWakeButton, isTrue);
    expect(inWin.wakeHabitId, equals('wake-up'));
    expect(inWin.toJson()['show_wake_button'], isTrue);
    expect(snapAt(DateTime(2026, 12, 24, 6, 44)).showWakeButton, isTrue);
    expect(
      snapAt(DateTime(2026, 12, 24, 6, 44), done: true).showWakeButton,
      isFalse,
    );
    expect(snapAt(DateTime(2026, 12, 24, 6, 45)).showWakeButton, isFalse);
  });

  test('timeline: now, midnights and wake windows still ahead', () {
    final times = widgetTimelineTimes(
      now: DateTime(2026, 12, 31, 6),
      goalFor: (day) => day.year == 2027 ? '06:55' : '07:00',
      graceMinutes: 15,
      days: 2,
    );
    expect(times, [
      DateTime(2026, 12, 31, 6),
      DateTime(2026, 12, 31, 7, 15),
      DateTime(2027),
      DateTime(2027, 1, 1, 4, 55),
      DateTime(2027, 1, 1, 7, 10),
    ]);
  });
}

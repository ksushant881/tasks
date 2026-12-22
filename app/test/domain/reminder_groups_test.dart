import 'package:tasks/domain/reminders/reminder_groups.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 18, 14, 0);

  test('groups reminders into overdue, today, upcoming, someday, done', () {
    final oldDone = now
        .subtract(const Duration(days: 31))
        .millisecondsSinceEpoch;
    final recentDone = now
        .subtract(const Duration(days: 2))
        .millisecondsSinceEpoch;

    final grouped = groupReminders([
      const Reminder(
        id: '1',
        title: 'Overdue',
        dueDate: '2026-12-17',
        updatedAt: 100,
      ),
      const Reminder(
        id: '2',
        title: 'Today',
        dueDate: '2026-12-18',
        remindTime: '17:00',
        updatedAt: 100,
      ),
      const Reminder(
        id: '3',
        title: 'Upcoming',
        dueDate: '2026-12-20',
        updatedAt: 100,
      ),
      const Reminder(id: '4', title: 'Someday', someday: true, updatedAt: 100),
      const Reminder(id: '8', title: 'No date', updatedAt: 100),
      Reminder(
        id: '5',
        title: 'Recent done',
        completedAt: recentDone,
        updatedAt: 100,
      ),
      Reminder(
        id: '6',
        title: 'Old done',
        completedAt: oldDone,
        updatedAt: 100,
      ),
      const Reminder(
        id: '7',
        title: 'Deleted',
        dueDate: '2026-12-18',
        deleted: true,
        updatedAt: 100,
      ),
    ], now);

    expect(grouped.overdue.map((r) => r.id), equals(['1']));
    expect(grouped.today.map((r) => r.id), equals(['2']));
    expect(grouped.noDate.map((r) => r.id), equals(['8']));
    expect(grouped.upcoming.map((r) => r.id), equals(['3']));
    expect(grouped.someday.map((r) => r.id), equals(['4']));
    expect(grouped.done.map((r) => r.id), equals(['5']));
  });

  test('Habit.effectiveShortLabel derives smart initials when unset', () {
    const cases = {
      'Gym': 'G',
      'Home food only': 'HF',
      'Water 2.5 L': 'W',
      'AI learning': 'AI',
      'DSA / HLD': 'DH',
      'Reading': 'R',
    };
    for (final e in cases.entries) {
      final h = Habit(
        id: 'id',
        name: e.key,
        kind: 'check',
        position: 0,
        updatedAt: 1,
      );
      expect(h.effectiveShortLabel, equals(e.value), reason: e.key);
    }
  });

  test('formatCount handles singular and plural', () {
    expect(formatCount(1, 'day left', 'days left'), equals('1 day left'));
    expect(formatCount(2, 'day left', 'days left'), equals('2 days left'));
  });

  test('isWeightSuspicious flags > 3 kg deviation from recent average', () {
    expect(isWeightSuspicious(71.45, [71.2, 71.5, 71.3]), isFalse);
    expect(isWeightSuspicious(61.4, [71.2, 71.5, 71.3]), isTrue);
    expect(isWeightSuspicious(70.0, const []), isFalse);
  });
}

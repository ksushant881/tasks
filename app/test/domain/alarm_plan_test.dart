import 'package:tasks/domain/notifications/alarm_plan.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 18, 14, 0); // Friday

  test('schedules reminder alarms using remindTime or defaultReminderTime', () {
    final plan = buildAlarmPlan(
      now: now,
      reminders: const [
        Reminder(
          id: 'r1',
          title: 'Evening call',
          dueDate: '2026-12-18',
          remindTime: '17:30',
          updatedAt: 100,
        ),
        Reminder(
          id: 'r2',
          title: 'Tomorrow default',
          dueDate: '2026-12-19',
          updatedAt: 100,
        ),
        Reminder(
          id: 'r3',
          title: 'Past morning',
          dueDate: '2026-12-18',
          remindTime: '09:00',
          updatedAt: 100,
        ),
      ],
      habits: const [],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: false,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
    );

    expect(plan.reminderAlarms, hasLength(2));
    expect(plan.reminderAlarms[0].reminderId, equals('r1'));
    expect(
      plan.reminderAlarms[0].fireAt,
      equals(DateTime(2026, 12, 18, 17, 30)),
    );
    expect(plan.reminderAlarms[1].reminderId, equals('r2'));
    expect(plan.reminderAlarms[1].fireAt, equals(DateTime(2026, 12, 19, 9, 0)));
  });

  test('evening habit nudge lists only unticked non-skipped habits', () {
    final plan = buildAlarmPlan(
      now: now,
      reminders: const [],
      habits: const [
        Habit(
          id: 'gym',
          name: 'Gym',
          kind: 'check',
          position: 0,
          updatedAt: 100,
        ),
        Habit(
          id: 'rest',
          name: 'Rest',
          kind: 'check',
          position: 1,
          skipWeekdays: ['FRI'],
          updatedAt: 100,
        ),
        Habit(
          id: 'water',
          name: 'Water',
          kind: 'check',
          position: 2,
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
      ],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: true,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
    );

    expect(plan.eveningNudge, isNotNull);
    expect(plan.eveningNudge!.body, equals('Water not ticked yet'));
    expect(plan.eveningNudge!.fireAt, equals(DateTime(2026, 12, 18, 21, 30)));
  });

  test(
    'morning weight notification schedules next morning when past 08:00',
    () {
      final plan = buildAlarmPlan(
        now: now,
        reminders: const [],
        habits: const [
          Habit(
            id: 'weight-kg',
            name: 'Weight (kg)',
            kind: 'number',
            position: 0,
            updatedAt: 100,
          ),
        ],
        entries: const [],
        defaultReminderTime: '09:00',
        eveningNudgeEnabled: false,
        eveningNudgeTime: '21:30',
        morningWeightEnabled: true,
        morningWeightTime: '08:00',
      );

      expect(plan.morningWeightAt, equals(DateTime(2026, 12, 19, 8, 0)));
    },
  );
}

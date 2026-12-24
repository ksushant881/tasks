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

  test('wake alarms plan bedtime and check-in for 06:30/8h and 05:00/9h', () {
    const wakeHabit = Habit(
      id: 'wake-up',
      name: 'Wake up',
      kind: 'check',
      position: 0,
      updatedAt: 100,
    );

    // 06:30 goal, 8h sleep -> bedtime 22:30, reminder 22:00.
    final p1 = buildAlarmPlan(
      now: DateTime(2026, 12, 24, 14, 0),
      reminders: const [],
      habits: const [wakeHabit],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: false,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: 'wake-up',
      wakeGoalTime: '06:30',
      wakeGraceMinutes: 15,
      wakeSleepMinutes: 480,
    );
    expect(p1.bedtimeReminder, isNotNull);
    expect(p1.bedtimeReminder!.fireAt, equals(DateTime(2026, 12, 24, 22, 0)));
    expect(
      p1.bedtimeReminder!.body,
      equals('Bedtime in 30 min. Phone down soon.'),
    );
    expect(p1.wakeCheckin, isNotNull);
    expect(p1.wakeCheckin!.fireAt, equals(DateTime(2026, 12, 25, 6, 30)));
    expect(p1.wakeCheckin!.timeoutAfterMs, equals(15 * 60 * 1000));

    // 05:00 goal, 9h sleep -> bedtime 20:00, reminder 19:30 (crosses midnight from goal).
    final p2 = buildAlarmPlan(
      now: DateTime(2026, 12, 24, 14, 0),
      reminders: const [],
      habits: const [wakeHabit],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: false,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: 'wake-up',
      wakeGoalTime: '05:00',
      wakeGraceMinutes: 10,
      wakeSleepMinutes: 540,
    );
    expect(p2.bedtimeReminder!.fireAt, equals(DateTime(2026, 12, 24, 19, 30)));
    expect(p2.wakeCheckin!.fireAt, equals(DateTime(2026, 12, 25, 5, 0)));

    // Off / no habit picked / habit deleted -> null.
    final off = buildAlarmPlan(
      now: now,
      reminders: const [],
      habits: const [wakeHabit],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: false,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
      wakeEnabled: false,
      wakeHabitId: 'wake-up',
    );
    expect(off.bedtimeReminder, isNull);
    expect(off.wakeCheckin, isNull);

    final noHabit = buildAlarmPlan(
      now: now,
      reminders: const [],
      habits: const [wakeHabit],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: false,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: null,
    );
    expect(noHabit.bedtimeReminder, isNull);
    expect(noHabit.wakeCheckin, isNull);

    final deletedHabit = buildAlarmPlan(
      now: now,
      reminders: const [],
      habits: const [],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: false,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: false,
      morningWeightTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: 'wake-up',
    );
    expect(deletedHabit.bedtimeReminder, isNull);
    expect(deletedHabit.wakeCheckin, isNull);
  });

  test('capAlarmPlanForIos caps at 60 keeping standing daily alarms first', () {
    const wakeHabit = Habit(
      id: 'wake-up',
      name: 'Wake up',
      kind: 'check',
      position: 0,
      updatedAt: 100,
    );
    const weightHabit = Habit(
      id: 'weight-kg',
      name: 'Weight (kg)',
      kind: 'number',
      position: 1,
      updatedAt: 100,
    );
    final reminders = [
      for (var i = 0; i < 70; i++)
        Reminder(
          id: 'r-$i',
          title: 'Task $i',
          dueDate: '2026-12-${(19 + (i ~/ 10)).toString().padLeft(2, '0')}',
          remindTime: '${(9 + (i % 10)).toString().padLeft(2, '0')}:00',
          updatedAt: 100,
        ),
    ];

    final fullPlan = buildAlarmPlan(
      now: now,
      reminders: reminders,
      habits: const [wakeHabit, weightHabit],
      entries: const [],
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: true,
      eveningNudgeTime: '21:30',
      morningWeightEnabled: true,
      morningWeightTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: 'wake-up',
      wakeGoalTime: '06:30',
      wakeGraceMinutes: 15,
      wakeSleepMinutes: 480,
    );
    // Android keeps all 70.
    expect(fullPlan.reminderAlarms, hasLength(70));

    final iosPlan = capAlarmPlanForIos(fullPlan);
    // 4 standing daily alarms + 56 soonest reminders = 60 total.
    expect(iosPlan.eveningNudge, isNotNull);
    expect(iosPlan.morningWeightAt, isNotNull);
    expect(iosPlan.bedtimeReminder, isNotNull);
    expect(iosPlan.wakeCheckin, isNotNull);
    expect(iosPlan.reminderAlarms, hasLength(56));
    expect(
      iosPlan.reminderAlarms.first.fireAt,
      equals(fullPlan.reminderAlarms.first.fireAt),
    );
    expect(
      iosPlan.reminderAlarms.last.fireAt,
      equals(fullPlan.reminderAlarms[55].fireAt),
    );
  });
}

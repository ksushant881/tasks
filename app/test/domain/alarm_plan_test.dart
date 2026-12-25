import 'package:tasks/domain/notifications/alarm_plan.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/domain/wake/wake_rules.dart';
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
    expect(p1.bedtimeReminders, hasLength(7));
    expect(
      p1.bedtimeReminders.first.fireAt,
      equals(DateTime(2026, 12, 24, 22, 0)),
    );
    expect(
      p1.bedtimeReminders.first.body,
      equals('Bedtime in 30 min. Phone down soon.'),
    );
    expect(p1.wakeCheckins, hasLength(7));
    expect(p1.wakeCheckins.first.fireAt, equals(DateTime(2026, 12, 25, 6, 30)));
    expect(p1.wakeCheckins.first.timeoutAfterMs, equals(15 * 60 * 1000));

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
    expect(
      p2.bedtimeReminders.first.fireAt,
      equals(DateTime(2026, 12, 24, 19, 30)),
    );
    expect(p2.wakeCheckins.first.fireAt, equals(DateTime(2026, 12, 25, 5, 0)));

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
    expect(off.bedtimeReminders, isEmpty);
    expect(off.wakeCheckins, isEmpty);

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
    expect(noHabit.bedtimeReminders, isEmpty);
    expect(noHabit.wakeCheckins, isEmpty);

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
    expect(deletedHabit.bedtimeReminders, isEmpty);
    expect(deletedHabit.wakeCheckins, isEmpty);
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
    // 2 + 7 + 7 standing notifications + 44 soonest reminders = 60 total.
    expect(iosPlan.eveningNudge, isNotNull);
    expect(iosPlan.morningWeightAt, isNotNull);
    expect(iosPlan.bedtimeReminders, hasLength(7));
    expect(iosPlan.wakeCheckins, hasLength(7));
    expect(iosPlan.reminderAlarms, hasLength(44));
    expect(
      iosPlan.reminderAlarms.first.fireAt,
      equals(fullPlan.reminderAlarms.first.fireAt),
    );
    expect(
      iosPlan.reminderAlarms.last.fireAt,
      equals(fullPlan.reminderAlarms[43].fireAt),
    );
  });

  test('wake-up notifications follow the goal of each day', () {
    AlarmPlan planAt(DateTime at, {List<HabitEntry> entries = const []}) =>
        buildAlarmPlan(
          now: at,
          reminders: const [],
          habits: const [
            Habit(
              id: 'wake-up',
              name: 'Wake up',
              kind: 'check',
              position: 0,
              updatedAt: 100,
            ),
          ],
          entries: entries,
          defaultReminderTime: '09:00',
          eveningNudgeEnabled: false,
          eveningNudgeTime: '21:30',
          morningWeightEnabled: false,
          morningWeightTime: '08:00',
          wakeEnabled: true,
          wakeHabitId: 'wake-up',
          wakeGoalTime: '09:00',
          wakeRamp: WakeRamp(
            targetTime: '06:30',
            from: DateTime(2027),
            to: DateTime(2027, 12, 31),
          ),
        );

    final plan = planAt(DateTime(2027, 1, 12, 23, 30));
    expect(plan.wakeCheckins.map((c) => c.fireAt).take(3), [
      DateTime(2027, 1, 13, 9),
      DateTime(2027, 1, 14, 8, 55),
      DateTime(2027, 1, 15, 8, 55),
    ]);
    expect(plan.bedtimeReminders.map((b) => b.fireAt).take(2), [
      DateTime(2027, 1, 13, 0, 30),
      DateTime(2027, 1, 14, 0, 25),
    ]);
    expect(plan.wakeCheckins, hasLength(7));
    expect(plan.bedtimeReminders, hasLength(7));

    // Done today: no check-in later today.
    final done = planAt(
      DateTime(2027, 1, 13, 7),
      entries: const [
        HabitEntry(
          date: '2027-01-13',
          habitId: 'wake-up',
          value: 'x',
          updatedAt: 1,
        ),
      ],
    );
    expect(done.wakeCheckins.first.fireAt, DateTime(2027, 1, 14, 8, 55));
  });
}

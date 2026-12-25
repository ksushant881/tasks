import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/domain/wake/wake_rules.dart';
import 'package:test/test.dart';

void main() {
  const wakeHabit = Habit(
    id: 'wake-up',
    name: 'Wake up',
    kind: 'check',
    position: 0,
    updatedAt: 1,
  );
  const weightHabit = Habit(
    id: 'weight-kg',
    name: 'Weight (kg)',
    kind: 'number',
    position: 1,
    updatedAt: 1,
  );

  test('canTickWakeHabit enforces goal + grace and allows untick anytime', () {
    final day = DateTime(2026, 12, 24);

    // goal 06:30 + 15 min = 06:45. 06:44 is allowed, 06:45 is refused.
    expect(
      canTickWakeHabit(
        now: DateTime(2026, 12, 24, 6, 44),
        day: day,
        goalTime: '06:30',
        graceMinutes: 15,
        currentlyDone: false,
      ),
      isTrue,
    );
    expect(
      canTickWakeHabit(
        now: DateTime(2026, 12, 24, 6, 45),
        day: day,
        goalTime: '06:30',
        graceMinutes: 15,
        currentlyDone: false,
      ),
      isFalse,
    );

    // Unticking after deadline is always allowed.
    expect(
      canTickWakeHabit(
        now: DateTime(2026, 12, 24, 10, 0),
        day: day,
        goalTime: '06:30',
        graceMinutes: 15,
        currentlyDone: true,
      ),
      isTrue,
    );

    // Grace 0: 06:29 allowed, 06:30 refused.
    expect(
      canTickWakeHabit(
        now: DateTime(2026, 12, 24, 6, 29),
        day: day,
        goalTime: '06:30',
        graceMinutes: 0,
        currentlyDone: false,
      ),
      isTrue,
    );
    expect(
      canTickWakeHabit(
        now: DateTime(2026, 12, 24, 6, 30),
        day: day,
        goalTime: '06:30',
        graceMinutes: 0,
        currentlyDone: false,
      ),
      isFalse,
    );
  });

  test('computeBedtime crosses midnight and formats reminder 30m earlier', () {
    final normal = computeBedtime(goalTime: '06:30', sleepMinutes: 480);
    expect(normal.bedtimeHour, equals(22));
    expect(normal.bedtimeMinute, equals(30));
    expect(normal.reminderHour, equals(22));
    expect(normal.reminderMinute, equals(0));

    final early = computeBedtime(goalTime: '05:00', sleepMinutes: 540);
    expect(early.bedtimeHour, equals(20));
    expect(early.bedtimeMinute, equals(0));
    expect(early.reminderHour, equals(19));
    expect(early.reminderMinute, equals(30));
  });

  test(
    'isWakeFeatureActive requires enabled + existing active check habit',
    () {
      expect(
        isWakeFeatureActive(
          enabled: false,
          wakeHabitId: 'wake-up',
          habits: const [wakeHabit],
        ),
        isFalse,
      );
      expect(
        isWakeFeatureActive(
          enabled: true,
          wakeHabitId: null,
          habits: const [wakeHabit],
        ),
        isFalse,
      );
      expect(
        isWakeFeatureActive(
          enabled: true,
          wakeHabitId: 'missing',
          habits: const [wakeHabit],
        ),
        isFalse,
      );
      expect(
        isWakeFeatureActive(
          enabled: true,
          wakeHabitId: 'weight-kg',
          habits: const [weightHabit],
        ),
        isFalse,
      );
      expect(
        isWakeFeatureActive(
          enabled: true,
          wakeHabitId: 'wake-up',
          habits: const [wakeHabit],
        ),
        isTrue,
      );
    },
  );

  test('isWidgetWakeWindow covers [goal - 2h, goal + grace) while undone', () {
    // 06:30 goal, 15m grace -> [04:30, 06:45)
    expect(
      isWidgetWakeWindow(
        now: DateTime(2026, 12, 24, 4, 29),
        goalTime: '06:30',
        graceMinutes: 15,
        wakeDone: false,
      ),
      isFalse,
    );
    expect(
      isWidgetWakeWindow(
        now: DateTime(2026, 12, 24, 4, 30),
        goalTime: '06:30',
        graceMinutes: 15,
        wakeDone: false,
      ),
      isTrue,
    );
    expect(
      isWidgetWakeWindow(
        now: DateTime(2026, 12, 24, 6, 44),
        goalTime: '06:30',
        graceMinutes: 15,
        wakeDone: false,
      ),
      isTrue,
    );
    expect(
      isWidgetWakeWindow(
        now: DateTime(2026, 12, 24, 6, 45),
        goalTime: '06:30',
        graceMinutes: 15,
        wakeDone: false,
      ),
      isFalse,
    );
    expect(
      isWidgetWakeWindow(
        now: DateTime(2026, 12, 24, 6, 0),
        goalTime: '06:30',
        graceMinutes: 15,
        wakeDone: true,
      ),
      isFalse,
    );
  });

  test('formatWakeDeadlineMessage formats HH:MM', () {
    expect(
      formatWakeDeadlineMessage(
        goalTime: '06:30',
        graceMinutes: 15,
        day: DateTime(2026, 12, 24),
        now: DateTime(2026, 12, 24, 9),
      ),
      equals('Wake goal was 06:45 today'),
    );
  });

  group('gradual goal', () {
    final ramp = WakeRamp(
      targetTime: '06:30',
      from: DateTime(2027),
      to: DateTime(2027, 12, 31),
    );
    String goal(DateTime day, [WakeRamp? r]) =>
        wakeGoalForDay(startTime: '09:00', day: day, ramp: r ?? ramp);

    test('stays at the start before and at the target after', () {
      expect(goal(DateTime(2026, 12, 25)), '09:00');
      expect(goal(DateTime(2027)), '09:00');
      expect(goal(DateTime(2027, 12, 31)), '06:30');
      expect(goal(DateTime(2028, 3)), '06:30');
      expect(
        wakeGoalForDay(startTime: '07:10', day: DateTime(2027, 6)),
        '07:10',
      );
    });

    test('reaches a target that is not a whole step away', () {
      final odd = WakeRamp(targetTime: '06:33', from: ramp.from, to: ramp.to);
      expect(goal(DateTime(2027, 12, 31), odd), '06:33');
    });

    test('moves in 5-minute steps, rounded toward the start', () {
      // 150 min over 364 days: the first full 5 min are reached on day 13.
      expect(goal(DateTime(2027, 1, 13)), '09:00');
      expect(goal(DateTime(2027, 1, 14)), '08:55');
      expect(goal(DateTime(2027, 7, 2)), '07:45'); // halfway, day 182
      expect(goal(DateTime(2027, 12, 30)), '06:35');
    });

    test('can also move later, and never steps back', () {
      final later = WakeRamp(
        targetTime: '10:00',
        from: DateTime(2027),
        to: DateTime(2027, 1, 13),
      );
      expect(goal(DateTime(2027, 1, 2), later), '09:05');
      var previous = '09:00';
      for (var i = 0; i < 366; i++) {
        final g = goal(DateTime(2027, 1, 1 + i));
        expect(g.compareTo(previous), lessThanOrEqualTo(0));
        previous = g;
      }
    });

    test('is stored as text; broken text means no change', () {
      final back = WakeRamp.parse(ramp.encode())!;
      expect(back.encode(), '06:30,2027-01-01,2027-12-31');
      expect(WakeRamp.parse(''), isNull);
      expect(WakeRamp.parse('06:30,2027-01-01'), isNull);
      expect(WakeRamp.parse('06:30,2027-01-01,2027-01-01'), isNull);
    });
  });

  test('late message names a past day', () {
    expect(
      formatWakeDeadlineMessage(
        goalTime: '09:00',
        graceMinutes: 15,
        day: DateTime(2026, 12, 23),
        now: DateTime(2026, 12, 24, 9),
      ),
      'Wake goal for 23 Dec was 09:15',
    );
  });
}

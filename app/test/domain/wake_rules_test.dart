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
      formatWakeDeadlineMessage(goalTime: '06:30', graceMinutes: 15),
      equals('Wake goal was 06:45 today'),
    );
  });
}

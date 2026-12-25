import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/data/widget/widget_bridge.dart';
import 'package:tasks/domain/sync/models.dart';

void main() {
  late AppDatabase db;
  final now = DateTime(2026, 12, 18, 14, 0);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.upsertReminder(
      const Reminder(
        id: '11111111-1111-4111-8111-111111111111',
        title: 'Existing task',
        dueDate: '2026-12-18',
        updatedAt: 1000,
      ),
    );
    await db.upsertReminder(
      const Reminder(
        id: '22222222-2222-4222-8222-222222222222',
        title: 'Already done',
        dueDate: '2026-12-18',
        completedAt: 1000,
        updatedAt: 1000,
      ),
    );
    await db.applySyncResult(
      const SyncResponse(
        cursor: 1,
        habits: [
          Habit(
            id: 'gym',
            name: 'Gym',
            kind: 'check',
            position: 0,
            updatedAt: 1000,
          ),
          Habit(
            id: 'weight-kg',
            name: 'Weight (kg)',
            kind: 'number',
            position: 1,
            updatedAt: 1000,
          ),
        ],
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'complete sets done and never reopens an already completed item',
    () async {
      final ok = await handleWidgetUri(
        Uri.parse('tasks://complete?id=11111111-1111-4111-8111-111111111111'),
        db: db,
        now: () => now,
      );
      expect(ok, isTrue);

      // Stale tap on already-completed item must keep it completed.
      final stale = await handleWidgetUri(
        Uri.parse('tasks://complete?id=22222222-2222-4222-8222-222222222222'),
        db: db,
        now: () => now,
      );
      expect(stale, isFalse);

      final unknown = await handleWidgetUri(
        Uri.parse('tasks://complete?id=nonexistent'),
        db: db,
        now: () => now,
      );
      expect(unknown, isFalse);

      final all = await db.getAllReminders();
      final r1 = all.firstWhere(
        (r) => r.id == '11111111-1111-4111-8111-111111111111',
      );
      final r2 = all.firstWhere(
        (r) => r.id == '22222222-2222-4222-8222-222222222222',
      );
      expect(r1.completedAt, isNotNull);
      expect(r2.completedAt, equals(1000));
    },
  );

  test('habit rejects unknown id and toggles known check habit', () async {
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://habit?id=unknown'),
        db: db,
        now: () => now,
      ),
      isFalse,
    );
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://habit?id=gym'),
        db: db,
        now: () => now,
      ),
      isTrue,
    );
    final entries = await db.getAllHabitEntries();
    expect(entries.single.value, equals('x'));
  });

  test('weight validates numeric range and habit existence', () async {
    for (final bad in ['-1', '500.01', '71.456', 'abc', '']) {
      expect(
        await handleWidgetUri(
          Uri.parse('tasks://weight?id=weight-kg&value=$bad'),
          db: db,
          now: () => now,
        ),
        isFalse,
        reason: 'expected $bad to be rejected',
      );
    }
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://weight?id=unknown&value=71.45'),
        db: db,
        now: () => now,
      ),
      isFalse,
    );
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://weight?id=weight-kg&value=71.45'),
        db: db,
        now: () => now,
      ),
      isTrue,
    );
    final entries = await db.getAllHabitEntries();
    expect(entries.single.value, equals('71.45'));
  });

  test('add validates title length 1..500 and parses dates', () async {
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://add?title='),
        db: db,
        now: () => now,
      ),
      isFalse,
    );
    final tooLong = 'a' * 501;
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://add?title=$tooLong'),
        db: db,
        now: () => now,
      ),
      isFalse,
    );
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://add?title=pay%20rent%20tomorrow%205pm'),
        db: db,
        now: () => now,
      ),
      isTrue,
    );
    final all = await db.getAllReminders();
    final created = all.firstWhere((r) => r.title == 'pay rent');
    expect(created.dueDate, equals('2026-12-19'));
    expect(created.remindTime, equals('17:00'));

    expect(
      await handleWidgetUri(
        Uri.parse('tasks://add?title=learn%20piano%20someday'),
        db: db,
        now: () => now,
      ),
      isTrue,
    );
    final updatedAll = await db.getAllReminders();
    final somedayItem = updatedAll.firstWhere((r) => r.title == 'learn piano');
    expect(somedayItem.dueDate, isNull);
    expect(somedayItem.someday, isTrue);
  });

  test('unknown host is ignored', () async {
    expect(
      await handleWidgetUri(
        Uri.parse('tasks://evil?id=1'),
        db: db,
        now: () => now,
      ),
      isFalse,
    );
  });

  test(
    'wake habit widget tap is refused after deadline, untick still allowed',
    () async {
      await db.applySyncResult(
        const SyncResponse(
          cursor: 2,
          habits: [
            Habit(
              id: 'wake-up',
              name: 'Wake up',
              kind: 'check',
              position: 2,
              updatedAt: 100,
            ),
          ],
        ),
      );
      await AppSettingsStore(db).setWakeSettings(
        const WakeSettings(
          enabled: true,
          habitId: 'wake-up',
          goalTime: '06:30',
          graceMinutes: 15,
          sleepMinutes: 480,
        ),
      );

      // 06:45 is refused.
      expect(
        await handleWidgetUri(
          Uri.parse('tasks://habit?id=wake-up'),
          db: db,
          now: () => DateTime(2026, 12, 24, 6, 45),
        ),
        isFalse,
      );
      expect(await db.getAllHabitEntries(), isEmpty);

      // 06:44 is allowed.
      expect(
        await handleWidgetUri(
          Uri.parse('tasks://habit?id=wake-up'),
          db: db,
          now: () => DateTime(2026, 12, 24, 6, 44),
        ),
        isTrue,
      );
      expect((await db.getAllHabitEntries()).single.value, equals('x'));

      // Unticking at 10:00 is allowed.
      expect(
        await handleWidgetUri(
          Uri.parse('tasks://habit?id=wake-up'),
          db: db,
          now: () => DateTime(2026, 12, 24, 10, 0),
        ),
        isTrue,
      );
      expect((await db.getAllHabitEntries()).single.value, equals(''));
    },
  );

  test('first widget tap of the day unticks a "No ..." habit', () async {
    await db.applySyncResult(
      const SyncResponse(
        cursor: 2,
        habits: [
          Habit(
            id: 'no-sugar',
            name: 'No sugar',
            kind: 'check',
            position: 3,
            updatedAt: 100,
          ),
        ],
      ),
    );
    Future<String> tap() async {
      await handleWidgetUri(
        Uri.parse('tasks://habit?id=no-sugar'),
        db: db,
        now: () => now,
      );
      return (await db.getAllHabitEntries()).single.value;
    }

    expect(await tap(), '');
    expect(await tap(), 'x');
  });
}

import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/notifications/notification_service.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/domain/sync/models.dart';

void main() {
  late AppDatabase db;
  final now = DateTime(2026, 12, 18, 23, 30);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.upsertReminder(
      const Reminder(
        id: '11111111-1111-4111-8111-111111111111',
        title: 'Call dad',
        dueDate: '2026-12-18',
        remindTime: '23:30',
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
            id: 'weight-kg',
            name: 'Weight (kg)',
            kind: 'number',
            position: 0,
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
    'Done marks reminder completed, never reopens, pushes widget & syncs',
    () async {
      var pushed = 0;
      var synced = 0;
      var rebuilt = 0;

      final changed = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionDone,
          payload: 'reminder:11111111-1111-4111-8111-111111111111',
        ),
        db: db,
        now: () => now,
        onPushWidget: () async => pushed++,
        onQueueSync: () async => synced++,
        onRebuildAlarms: () async => rebuilt++,
      );

      expect(changed, isTrue);
      expect(pushed, 1);
      expect(synced, 1);
      expect(rebuilt, 1);

      final all = await db.getAllReminders();
      final updated = all.firstWhere(
        (r) => r.id == '11111111-1111-4111-8111-111111111111',
      );
      expect(updated.completedAt, now.millisecondsSinceEpoch);

      // Tapping Done on an already-completed reminder must not reopen it.
      final changedAgain = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionDone,
          payload: 'reminder:22222222-2222-4222-8222-222222222222',
        ),
        db: db,
        now: () => now,
        onPushWidget: () async => pushed++,
        onQueueSync: () async => synced++,
        onRebuildAlarms: () async => rebuilt++,
      );
      expect(changedAgain, isFalse);
      final stillDone = (await db.getAllReminders()).firstWhere(
        (r) => r.id == '22222222-2222-4222-8222-222222222222',
      );
      expect(stillDone.completedAt, 1000);
    },
  );

  test(
    'Snooze 1 h shifts dueDate across midnight and updates remindTime',
    () async {
      var pushed = 0;
      var synced = 0;
      var rebuilt = 0;

      final changed = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionSnooze1h,
          payload: 'reminder:11111111-1111-4111-8111-111111111111',
        ),
        db: db,
        now: () => now,
        onPushWidget: () async => pushed++,
        onQueueSync: () async => synced++,
        onRebuildAlarms: () async => rebuilt++,
      );

      expect(changed, isTrue);
      expect(pushed, 1);
      expect(synced, 1);
      expect(rebuilt, 1);

      final updated = (await db.getAllReminders()).firstWhere(
        (r) => r.id == '11111111-1111-4111-8111-111111111111',
      );
      expect(updated.dueDate, '2026-12-19');
      expect(updated.remindTime, '00:30');
    },
  );

  test('Tomorrow moves dueDate to next day', () async {
    final changed = await handleNotificationAction(
      const NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: actionTomorrow,
        payload: 'reminder:11111111-1111-4111-8111-111111111111',
      ),
      db: db,
      now: () => now,
      onPushWidget: () async {},
      onQueueSync: () async {},
      onRebuildAlarms: () async {},
    );

    expect(changed, isTrue);
    final updated = (await db.getAllReminders()).firstWhere(
      (r) => r.id == '11111111-1111-4111-8111-111111111111',
    );
    expect(updated.dueDate, '2026-12-19');
    expect(updated.remindTime, '23:30');
  });

  test(
    'Weight inline reply validates range and persists 2-decimal value',
    () async {
      final invalid = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionWeightReply,
          input: '999',
        ),
        db: db,
        now: () => now,
        onPushWidget: () async {},
        onQueueSync: () async {},
        onRebuildAlarms: () async {},
      );
      expect(invalid, isFalse);

      final valid = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionWeightReply,
          input: '71.4',
        ),
        db: db,
        now: () => now,
        onPushWidget: () async {},
        onQueueSync: () async {},
        onRebuildAlarms: () async {},
      );
      expect(valid, isTrue);

      final entries = await db.getAllHabitEntries();
      expect(entries.length, 1);
      expect(entries.first.habitId, 'weight-kg');
      expect(entries.first.value, '71.40');
    },
  );

  test(
    'Im up action ticks wake habit before deadline and does nothing after',
    () async {
      await db.applySyncResult(
        const SyncResponse(
          cursor: 2,
          habits: [
            Habit(
              id: 'wake-up',
              name: 'Wake up',
              kind: 'check',
              position: 1,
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

      var synced = 0;
      // After deadline (06:45): does nothing.
      final lateResult = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionImUp,
          payload: 'wake:wake-up',
        ),
        db: db,
        now: () => DateTime(2026, 12, 24, 6, 45),
        onPushWidget: () async {},
        onQueueSync: () async => synced++,
        onRebuildAlarms: () async {},
      );
      expect(lateResult, isFalse);
      expect(synced, equals(0));
      expect(await db.getAllHabitEntries(), isEmpty);

      // Before deadline (06:44): ticks wake habit and queues sync.
      final okResult = await handleNotificationAction(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: actionImUp,
          payload: 'wake:wake-up',
        ),
        db: db,
        now: () => DateTime(2026, 12, 24, 6, 44),
        onPushWidget: () async {},
        onQueueSync: () async => synced++,
        onRebuildAlarms: () async {},
      );
      expect(okResult, isTrue);
      expect(synced, equals(1));
      final entries = await db.getAllHabitEntries();
      expect(entries, hasLength(1));
      expect(entries.single.habitId, equals('wake-up'));
      expect(entries.single.value, equals('x'));
    },
  );
}

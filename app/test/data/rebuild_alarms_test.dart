import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/notifications/notification_service.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/domain/sync/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a rebuild keeps shown notifications and drops only done ones',
    () async {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      FlutterSecureStorage.setMockInitialValues({});
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final now = DateTime(2026, 12, 25, 9, 5);
      Reminder reminder(String id, {int? completedAt}) => Reminder(
        id: id,
        title: id,
        dueDate: '2026-12-25',
        remindTime: '09:00',
        completedAt: completedAt,
        updatedAt: 1,
      );
      await db.upsertReminder(reminder('open'));
      await db.upsertReminder(reminder('done', completedAt: 1));
      await db.applySyncResult(
        const SyncResponse(
          cursor: 1,
          habits: [
            Habit(
              id: 'claude-usage',
              name: '30 0 31 0',
              kind: 'check',
              position: 0,
              active: false,
              updatedAt: 1,
            ),
          ],
        ),
      );

      final open = reminderNotificationId('open');
      final done = reminderNotificationId('done');
      const stale = 4242;
      final cancelled = <int>[];
      final calls = <String>[];
      final shown = <Map<dynamic, dynamic>>[];
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'show') shown.add(call.arguments as Map);
        switch (call.method) {
          case 'pendingNotificationRequests':
            return [
              for (final id in [stale, bedtimeSnoozeNotificationId]) {'id': id},
            ];
          case 'getActiveNotifications':
            return [
              for (final id in [open, done, wakeCheckinNotificationId])
                {'id': id},
            ];
          case 'cancel':
            cancelled.add((call.arguments as Map)['id'] as int);
            return null;
          case 'initialize':
          case 'requestNotificationsPermission':
          case 'canScheduleExactNotifications':
            return true;
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await NotificationService(FlutterLocalNotificationsPlugin())
          .rebuildAlarms(
            db: db,
            settingsStore: AppSettingsStore(db),
            now: () => now,
          );

      expect(calls, isNot(contains('cancelAll')));
      expect(cancelled, [stale, done]);
      final claude = shown.single;
      expect(claude['title'], 'Claude: 5 h 70% left · week 69% left');
      expect((claude['platformSpecifics'] as Map)['ongoing'], isTrue);

      // Resets in 20 hours with half of the week used: one alert, not two.
      final reset =
          now.add(const Duration(hours: 20)).millisecondsSinceEpoch ~/ 1000;
      await db.applySyncResult(
        SyncResponse(
          cursor: 2,
          habits: [
            Habit(
              id: 'claude-usage',
              name: '30 0 50 $reset',
              kind: 'check',
              position: 0,
              active: false,
              updatedAt: now.millisecondsSinceEpoch,
            ),
          ],
        ),
      );
      shown.clear();
      for (var i = 0; i < 2; i++) {
        await NotificationService(FlutterLocalNotificationsPlugin())
            .rebuildAlarms(
              db: db,
              settingsStore: AppSettingsStore(db),
              now: () => now,
            );
      }
      expect(
        [for (final n in shown) n['id']],
        [
          claudeUsageNotificationId,
          claudeAlertNotificationId,
          claudeUsageNotificationId,
        ],
      );
    },
  );
}

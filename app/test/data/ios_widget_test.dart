import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasks/core/platform.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/data/widget/widget_bridge.dart';
import 'package:tasks/domain/sync/models.dart';

/// Read by `ios/SnapshotCheck/main.swift` too. After a wanted change, rewrite
/// it with `flutter test test/data/ios_widget_test.dart --update-goldens`.
const _fixturePath = 'test/fixtures/widget_timeline.json';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const homeWidget = MethodChannel('home_widget');
  final calls = <MethodCall>[];

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    calls.clear();
    messenger.setMockMethodCallHandler(homeWidget, (call) async {
      calls.add(call);
      return true;
    });
    messenger.setMockMethodCallHandler(
      iosNative,
      (call) async => call.method == 'appGroup' ? 'group.test.TEAM' : null,
    );
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test(
    'saves timed snapshots in the App Group and reloads the widget',
    () async {
      FlutterSecureStorage.setMockInitialValues({'tasks_bearer_token': 'x'});
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final settings = AppSettingsStore(db);
      await db.setMeta('server_url', 'https://example.test');
      await settings.setWakeSettings(
        const WakeSettings(
          enabled: true,
          habitId: 'wake-up',
          goalTime: '07:00',
          graceMinutes: 15,
          sleepMinutes: 480,
        ),
      );
      await db.applySyncResult(
        const SyncResponse(
          cursor: 1,
          reminders: [
            Reminder(
              id: 'r1',
              title: 'Call bank',
              dueDate: '2026-12-18',
              remindTime: '17:00',
              updatedAt: 1,
            ),
          ],
          habits: [
            Habit(
              id: 'wake-up',
              name: 'Wake up',
              kind: 'check',
              position: 0,
              updatedAt: 1,
            ),
            Habit(
              id: 'no-sugar',
              name: 'No sugar',
              kind: 'check',
              position: 1,
              updatedAt: 1,
            ),
            Habit(
              id: 'weight-kg',
              name: 'Weight (kg)',
              kind: 'number',
              position: 2,
              updatedAt: 1,
            ),
          ],
          habitEntries: [
            HabitEntry(
              date: '2026-12-18',
              habitId: 'wake-up',
              value: 'x',
              updatedAt: 1,
            ),
          ],
        ),
      );

      await WidgetBridge.pushSnapshot(
        db: db,
        settings: settings,
        now: () => DateTime(2026, 12, 18, 14),
      );

      expect(calls.map((c) => c.method), [
        'setAppGroupId',
        'saveWidgetData',
        'updateWidget',
      ]);
      expect(calls[0].arguments, {'groupId': 'group.test.TEAM'});
      expect((calls[2].arguments as Map)['ios'], 'TasksWidget');
      final saved = calls[1].arguments as Map;
      expect(saved['id'], 'tasks_timeline');
      final timeline = (jsonDecode(saved['data'] as String) as List)
          .cast<Map<String, dynamic>>();

      if (autoUpdateGoldenFiles) {
        File(_fixturePath).writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert(timeline)}\n',
        );
      }
      final fixture = (jsonDecode(
        File(_fixturePath).readAsStringSync(),
      ) as List).cast<Map<String, dynamic>>();
      // Milliseconds depend on the time zone, the distances don't.
      List<dynamic> relative(List<dynamic> list) => [
        for (final e in list.cast<Map<String, dynamic>>())
          {
            'after': (e['at'] as int) - ((list.first as Map)['at'] as int),
            'snapshot': e['snapshot'],
          },
      ];
      expect(relative(timeline), relative(fixture));

      // At the next midnight the ticks are gone, except the "No ..." default.
      final midnight = timeline[1]['snapshot'] as Map<String, dynamic>;
      expect(midnight['date_label'], 'Saturday, 19 Dec');
      expect(
        {
          for (final h
              in (midnight['habits'] as List).cast<Map<String, dynamic>>())
            h['id']: h['done'],
        },
        {'wake-up': false, 'no-sugar': true, 'weight-kg': false},
      );
      expect(
        [
          for (final e in timeline)
            (e['snapshot'] as Map<String, dynamic>)['show_wake_button'],
        ],
        [false, false, true, false, false, true, false],
      );

      await settings.setVoiceNotes(false);
      await WidgetBridge.pushSnapshot(
        db: db,
        settings: settings,
        now: () => DateTime(2026, 12, 18, 14),
      );
      final silent = jsonDecode(
        (calls.lastWhere((c) => c.method == 'saveWidgetData').arguments
                as Map)['data']
            as String,
      ) as List;
      expect(((silent.first as Map)['snapshot'] as Map)['voice_notes'], false);
    },
  );
}

import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/repositories/tasks_repository.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/data/sync/sync_client.dart';
import 'package:tasks/data/sync/sync_service.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> _map = {};

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _map[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _map.remove(key);
    } else {
      _map[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _map.remove(key);
  }
}

void main() {
  late AppDatabase db;
  late AppSettingsStore settings;
  late TasksRepository repo;
  late DateTime now;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    settings = AppSettingsStore(db, _FakeSecureStorage());
    now = DateTime(2026, 12, 18, 14, 0);
    repo = TasksRepository(db: db, now: () => now);
    await settings.setServerUrl('https://tasks.example.com');
    await settings.setToken('dev-token');
  });

  tearDown(() async {
    await db.close();
  });

  test('offline create then sync clears dirty and updates cursor', () async {
    final created = await repo.createReminder(
      title: 'Pay rent',
      dueDate: '2026-12-20',
    );
    expect(created.dirty, isTrue);

    final mockClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['since'], equals(0));
      final rems = body['reminders'] as List<dynamic>;
      expect(rems, hasLength(1));
      return http.Response(
        jsonEncode({
          'cursor': 1,
          'reminders': [
            {...rems.first as Map<String, dynamic>, 'rev': 1},
          ],
          'habits': <dynamic>[],
          'habit_entries': <dynamic>[],
        }),
        200,
      );
    });

    final service = SyncService(
      db: db,
      settings: settings,
      client: SyncClient(mockClient),
      now: () => now,
    );
    final res = await service.syncNow();
    expect(res.isOk, isTrue);
    expect(await db.getCursor(), equals(1));
    expect(await db.getDirtyReminders(), isEmpty);
  });

  test('401 surfaces authError in settings', () async {
    final mockClient = MockClient(
      (req) async => http.Response('{"error":"unauthorized"}', 401),
    );
    final service = SyncService(
      db: db,
      settings: settings,
      client: SyncClient(mockClient),
      now: () => now,
    );

    final res = await service.syncNow();
    expect(res.isOk, isFalse);
    expect(res.isUnauthorized, isTrue);

    final cfg = await settings.load();
    expect(cfg.authError, isTrue);
    expect(cfg.lastSyncError, contains('401'));
  });

  test('500 triggers backoff and blocks immediate non-forced retry', () async {
    var calls = 0;
    final mockClient = MockClient((req) async {
      calls++;
      return http.Response('{"error":"boom"}', 500);
    });
    final service = SyncService(
      db: db,
      settings: settings,
      client: SyncClient(mockClient),
      now: () => now,
    );

    await service.syncNow();
    expect(calls, equals(1));

    // Non-forced retry 5 seconds later is skipped by backoff.
    now = now.add(const Duration(seconds: 5));
    final skipped = await service.syncNow();
    expect(calls, equals(1));
    expect(skipped.errorMessage, contains('backoff'));

    // Forced retry bypasses backoff.
    await service.syncNow(force: true);
    expect(calls, equals(2));
  });

  test('sendEverything resets cursor and marks all rows dirty', () async {
    await repo.createReminder(title: 'Item A');
    await db.setMeta('cursor', '42');

    int? sentSince;
    int? sentCount;
    final mockClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      sentSince = body['since'] as int;
      sentCount = (body['reminders'] as List<dynamic>).length;
      return http.Response(
        jsonEncode({
          'cursor': 43,
          'reminders': <dynamic>[],
          'habits': <dynamic>[],
          'habit_entries': <dynamic>[],
        }),
        200,
      );
    });

    final service = SyncService(
      db: db,
      settings: settings,
      client: SyncClient(mockClient),
      now: () => now,
    );
    await service.sendEverything();
    expect(sentSince, equals(0));
    expect(sentCount, equals(1));
    expect(await db.getCursor(), equals(43));
  });

  test('syncs journal entries and marks them clean', () async {
    await repo.createJournalEntry(
      kind: 'good_thing',
      text: 'Great walk outside',
    );
    expect(await db.getDirtyJournalEntries(), hasLength(1));

    int? sentJournalCount;
    final mockClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final journals = body['journal_entries'] as List<dynamic>;
      sentJournalCount = journals.length;
      return http.Response(
        jsonEncode({
          'cursor': 10,
          'reminders': <dynamic>[],
          'habits': <dynamic>[],
          'habit_entries': <dynamic>[],
          'journal_entries': [
            {...journals.first as Map<String, dynamic>, 'rev': 1},
          ],
        }),
        200,
      );
    });

    final service = SyncService(
      db: db,
      settings: settings,
      client: SyncClient(mockClient),
      now: () => now,
    );
    final res = await service.syncNow();
    expect(res.isOk, isTrue);
    expect(sentJournalCount, equals(1));
    expect(await db.getDirtyJournalEntries(), isEmpty);
  });
}

import 'package:tasks/domain/sync/merge.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  group('Sync merge rules', () {
    test('offline edits then sync clears dirty when server accepts', () {
      final local = [
        const Reminder(
          id: 'r1',
          title: 'Offline item',
          updatedAt: 2000,
          dirty: true,
        ),
      ];
      const resp = SyncResponse(
        cursor: 5,
        reminders: [
          Reminder(id: 'r1', title: 'Offline item', updatedAt: 2000, rev: 5),
        ],
      );

      final merged = applySyncResponse(
        localReminders: local,
        localEntries: const [],
        response: resp,
      );

      expect(merged.cursor, equals(5));
      expect(merged.reminders, hasLength(1));
      expect(merged.reminders.first.dirty, isFalse);
      expect(merged.reminders.first.rev, equals(5));
    });

    test('server newer wins over dirty local edit', () {
      const local = Reminder(
        id: 'r1',
        title: 'Local older',
        updatedAt: 1000,
        dirty: true,
      );
      const server = Reminder(
        id: 'r1',
        title: 'Server newer',
        updatedAt: 2000,
        rev: 3,
      );

      final res = mergeReminder(local, server);
      expect(res.title, equals('Server newer'));
      expect(res.dirty, isFalse);
      expect(res.rev, equals(3));
    });

    test('losing write gets server row back and clears dirty', () {
      final local = [
        const Reminder(
          id: 'r1',
          title: 'Stale phone edit',
          updatedAt: 1000,
          dirty: true,
        ),
      ];
      const resp = SyncResponse(
        cursor: 4,
        reminders: [
          Reminder(
            id: 'r1',
            title: 'Authoritative server',
            updatedAt: 2500,
            rev: 4,
          ),
        ],
      );

      final merged = applySyncResponse(
        localReminders: local,
        localEntries: const [],
        response: resp,
      );

      expect(merged.reminders.single.title, equals('Authoritative server'));
      expect(merged.reminders.single.dirty, isFalse);
    });

    test('local newer than server stays dirty for next push', () {
      const local = Reminder(
        id: 'r1',
        title: 'Newer local edit',
        updatedAt: 3000,
        dirty: true,
      );
      const server = Reminder(
        id: 'r1',
        title: 'Older server',
        updatedAt: 2000,
        rev: 3,
      );

      final res = mergeReminder(local, server);
      expect(res.title, equals('Newer local edit'));
      expect(res.dirty, isTrue);
    });

    test('full_resync drops clean missing reminders but keeps dirty ones', () {
      final local = [
        const Reminder(id: 'purged', title: 'Old clean', updatedAt: 100),
        const Reminder(
          id: 'unsynced',
          title: 'Local unsynced',
          updatedAt: 5000,
          dirty: true,
        ),
      ];
      const resp = SyncResponse(
        cursor: 10,
        fullResync: true,
        reminders: [
          Reminder(id: 'live', title: 'Live server', updatedAt: 2000, rev: 10),
        ],
      );

      final merged = applySyncResponse(
        localReminders: local,
        localEntries: const [],
        response: resp,
      );

      final ids = merged.reminders.map((r) => r.id).toSet();
      expect(ids, equals({'live', 'unsynced'}));
    });

    test('habit entry LWW respects updated_at and clears dirty', () {
      const local = HabitEntry(
        date: '2026-12-18',
        habitId: 'gym',
        value: 'x',
        updatedAt: 1000,
        dirty: true,
      );
      const server = HabitEntry(
        date: '2026-12-18',
        habitId: 'gym',
        value: '-',
        updatedAt: 2000,
        rev: 7,
      );

      final merged = mergeHabitEntry(local, server);
      expect(merged.value, equals('-'));
      expect(merged.dirty, isFalse);
      expect(merged.rev, equals(7));
    });

    test('journal entry LWW respects updated_at and clears dirty', () {
      const local = JournalEntry(
        id: 'j1',
        kind: 'good_thing',
        date: '2026-12-22',
        createdAt: 1000,
        transcriptStatus: 'pending',
        updatedAt: 1000,
        dirty: true,
      );
      const server = JournalEntry(
        id: 'j1',
        kind: 'good_thing',
        date: '2026-12-22',
        createdAt: 1000,
        text: 'Had a great walk',
        transcriptStatus: 'done',
        updatedAt: 2000,
        rev: 8,
      );

      final merged = mergeJournalEntry(local, server);
      expect(merged.text, equals('Had a great walk'));
      expect(merged.transcriptStatus, equals('done'));
      expect(merged.dirty, isFalse);
    });

    test('prepareFullPush resets cursor and marks all rows dirty', () {
      final plan = prepareFullPush(
        reminders: const [
          Reminder(id: 'r1', title: 'A', updatedAt: 100, dirty: false),
        ],
        entries: const [
          HabitEntry(
            date: '2026-12-18',
            habitId: 'gym',
            value: 'x',
            updatedAt: 100,
            dirty: false,
          ),
        ],
      );

      expect(plan.cursor, equals(0));
      expect(plan.reminders.single.dirty, isTrue);
      expect(plan.entries.single.dirty, isTrue);
    });

    test('exponential backoff scales and caps at 15 minutes', () {
      expect(nextBackoffDelay(0), equals(const Duration(seconds: 30)));
      expect(nextBackoffDelay(1), equals(const Duration(seconds: 60)));
      expect(nextBackoffDelay(2), equals(const Duration(seconds: 120)));
      expect(nextBackoffDelay(5), equals(const Duration(minutes: 15)));
      expect(nextBackoffDelay(10), equals(const Duration(minutes: 15)));
    });
  });
}

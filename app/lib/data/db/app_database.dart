import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/sync/merge.dart';
import '../../domain/sync/models.dart' as domain;

part 'app_database.g.dart';

/// Local reminders table mirroring the server schema plus a local [dirty] flag.
@DataClassName('ReminderRow')
class Reminders extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get dueDate => text().nullable()();
  TextColumn get remindTime => text().nullable()();
  IntColumn get completedAt => integer().nullable()();
  BoolColumn get someday => boolean().withDefault(const Constant(false))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Habit definitions owned by the vault tool and synced down to the phone.
@DataClassName('HabitRow')
class Habits extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  IntColumn get position => integer()();
  TextColumn get skipWeekdaysJson => text().withDefault(const Constant('[]'))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  TextColumn get shortLabel => text().nullable()();
  IntColumn get updatedAt => integer()();
  IntColumn get rev => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Daily habit ticks and numeric entries (such as weight).
@DataClassName('HabitEntryRow')
class HabitEntries extends Table {
  TextColumn get date => text()();
  TextColumn get habitId => text()();
  TextColumn get value => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {date, habitId};
}

/// Key-value store for sync cursor, errors, and non-secret settings.
class SyncMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Opens the persistent SQLite database in the app's documents directory.
LazyDatabase openAppDatabase() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/tasks.db');
    return NativeDatabase.createInBackground(
      file,
      setup: (rawDb) {
        rawDb.execute('PRAGMA journal_mode = WAL;');
        rawDb.execute('PRAGMA busy_timeout = 5000;');
      },
    );
  });
}

/// Primary Drift database for the Tasks app.
@DriftDatabase(tables: [Reminders, Habits, HabitEntries, SyncMeta])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(reminders, reminders.someday);
      }
    },
  );

  Future<String?> getMeta(String key) async {
    final row = await (select(
      syncMeta,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setMeta(String key, String value) async {
    await into(
      syncMeta,
    ).insertOnConflictUpdate(SyncMetaCompanion.insert(key: key, value: value));
  }

  Future<void> deleteMeta(String key) async {
    await (delete(syncMeta)..where((t) => t.key.equals(key))).go();
  }

  Future<int> getCursor() async {
    final raw = await getMeta('cursor');
    return int.tryParse(raw ?? '0') ?? 0;
  }

  Future<List<domain.Reminder>> getAllReminders() async {
    final rows = await select(reminders).get();
    return [for (final r in rows) _toDomainReminder(r)];
  }

  Future<List<domain.Reminder>> getDirtyReminders() async {
    final rows = await (select(
      reminders,
    )..where((t) => t.dirty.equals(true))).get();
    return [for (final r in rows) _toDomainReminder(r)];
  }

  Future<List<domain.HabitEntry>> getAllHabitEntries() async {
    final rows = await select(habitEntries).get();
    return [for (final e in rows) _toDomainEntry(e)];
  }

  Future<List<domain.HabitEntry>> getDirtyHabitEntries() async {
    final rows = await (select(
      habitEntries,
    )..where((t) => t.dirty.equals(true))).get();
    return [for (final e in rows) _toDomainEntry(e)];
  }

  Future<List<domain.Habit>> getAllHabits() async {
    final rows = await (select(
      habits,
    )..orderBy([(t) => OrderingTerm.asc(t.position)])).get();
    return [for (final h in rows) _toDomainHabit(h)];
  }

  Future<void> upsertReminder(domain.Reminder r) async {
    await into(reminders).insertOnConflictUpdate(
      RemindersCompanion(
        id: Value(r.id),
        title: Value(r.title),
        notes: Value(r.notes),
        dueDate: Value(r.dueDate),
        remindTime: Value(r.remindTime),
        completedAt: Value(r.completedAt),
        someday: Value(r.someday),
        deleted: Value(r.deleted),
        updatedAt: Value(r.updatedAt),
        rev: Value(r.rev),
        dirty: Value(r.dirty),
      ),
    );
  }

  Future<void> upsertHabitEntry(domain.HabitEntry e) async {
    await into(habitEntries).insertOnConflictUpdate(
      HabitEntriesCompanion(
        date: Value(e.date),
        habitId: Value(e.habitId),
        value: Value(e.value),
        updatedAt: Value(e.updatedAt),
        rev: Value(e.rev),
        dirty: Value(e.dirty),
      ),
    );
  }

  Future<void> setHabitShortLabel(String habitId, String? shortLabel) async {
    await (update(habits)..where((t) => t.id.equals(habitId))).write(
      HabitsCompanion(shortLabel: Value(shortLabel)),
    );
  }

  /// Applies a server sync response atomically in one SQLite transaction.
  Future<void> applySyncResult(domain.SyncResponse response) async {
    await transaction(() async {
      final localReminders = await getAllReminders();
      final localEntries = await getAllHabitEntries();
      final existingHabits = await getAllHabits();
      final shortByHabit = {for (final h in existingHabits) h.id: h.shortLabel};

      final merged = applySyncResponse(
        localReminders: localReminders,
        localEntries: localEntries,
        response: response,
      );

      if (response.fullResync) {
        final keepIds = {for (final r in merged.reminders) r.id};
        for (final r in localReminders) {
          if (!keepIds.contains(r.id)) {
            await (delete(reminders)..where((t) => t.id.equals(r.id))).go();
          }
        }
      }

      for (final r in merged.reminders) {
        await upsertReminder(r);
      }
      for (final h in merged.habits) {
        await into(habits).insertOnConflictUpdate(
          HabitsCompanion(
            id: Value(h.id),
            name: Value(h.name),
            kind: Value(h.kind),
            position: Value(h.position),
            skipWeekdaysJson: Value(jsonEncode(h.skipWeekdays)),
            active: Value(h.active),
            shortLabel: Value(shortByHabit[h.id]),
            updatedAt: Value(h.updatedAt),
            rev: Value(h.rev),
          ),
        );
      }
      for (final e in merged.entries) {
        await upsertHabitEntry(e);
      }

      await setMeta('cursor', merged.cursor.toString());
    });
  }

  /// Resets the sync cursor to 0 and marks all local rows dirty.
  Future<void> markAllDirtyForFullPush() async {
    await transaction(() async {
      final localReminders = await getAllReminders();
      final localEntries = await getAllHabitEntries();
      final plan = prepareFullPush(
        reminders: localReminders,
        entries: localEntries,
      );
      for (final r in plan.reminders) {
        await upsertReminder(r);
      }
      for (final e in plan.entries) {
        await upsertHabitEntry(e);
      }
      await setMeta('cursor', plan.cursor.toString());
    });
  }

  Stream<List<domain.Reminder>> watchLiveReminders() {
    return (select(reminders)..where((t) => t.deleted.equals(false)))
        .watch()
        .map((rows) => [for (final r in rows) _toDomainReminder(r)]);
  }

  Stream<List<domain.Habit>> watchActiveHabits() {
    return (select(habits)
          ..where((t) => t.active.equals(true))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .watch()
        .map((rows) => [for (final h in rows) _toDomainHabit(h)]);
  }

  Stream<List<domain.HabitEntry>> watchAllHabitEntries() {
    return select(habitEntries)
        .watch()
        .map((rows) => [for (final e in rows) _toDomainEntry(e)]);
  }

  static domain.Reminder _toDomainReminder(ReminderRow r) {
    return domain.Reminder(
      id: r.id,
      title: r.title,
      notes: r.notes,
      dueDate: r.dueDate,
      remindTime: r.remindTime,
      completedAt: r.completedAt,
      someday: r.someday,
      deleted: r.deleted,
      updatedAt: r.updatedAt,
      rev: r.rev,
      dirty: r.dirty,
    );
  }

  static domain.Habit _toDomainHabit(HabitRow h) {
    final skip = (jsonDecode(h.skipWeekdaysJson) as List<dynamic>)
        .map((e) => e as String)
        .toList();
    return domain.Habit(
      id: h.id,
      name: h.name,
      kind: h.kind,
      position: h.position,
      skipWeekdays: skip,
      active: h.active,
      shortLabel: h.shortLabel,
      updatedAt: h.updatedAt,
      rev: h.rev,
    );
  }

  static domain.HabitEntry _toDomainEntry(HabitEntryRow e) {
    return domain.HabitEntry(
      date: e.date,
      habitId: e.habitId,
      value: e.value,
      updatedAt: e.updatedAt,
      rev: e.rev,
      dirty: e.dirty,
    );
  }
}

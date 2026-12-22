import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/domain/reminders/reminder_groups.dart';

void main() {
  test('migrates v1 database to v2 keeping undated items as no-date', () async {
    final dir = Directory.systemTemp.createTempSync('tasks_mig_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final dbFile = File('${dir.path}/tasks.db');

    // Create a v1 database using raw sqlite3 without the someday column.
    final raw = sqlite.sqlite3.open(dbFile.path);
    raw.execute('''
      CREATE TABLE reminders (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        due_date TEXT NULL,
        remind_time TEXT NULL,
        completed_at INTEGER NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL,
        rev INTEGER NOT NULL DEFAULT 0,
        dirty INTEGER NOT NULL DEFAULT 1
      );
      CREATE TABLE habits (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        position INTEGER NOT NULL,
        skip_weekdays_json TEXT NOT NULL DEFAULT '[]',
        active INTEGER NOT NULL DEFAULT 1,
        short_label TEXT NULL,
        updated_at INTEGER NOT NULL,
        rev INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE habit_entries (
        date TEXT NOT NULL,
        habit_id TEXT NOT NULL,
        value TEXT NOT NULL DEFAULT '',
        updated_at INTEGER NOT NULL,
        rev INTEGER NOT NULL DEFAULT 0,
        dirty INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY (date, habit_id)
      );
      CREATE TABLE sync_meta (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL
      );
      PRAGMA user_version = 1;
    ''');
    raw.execute('''
      INSERT INTO reminders (id, title, updated_at)
      VALUES ('r-undated', 'Buy milk', 1000);
    ''');
    raw.close();

    final db = AppDatabase(NativeDatabase(dbFile));
    addTearDown(() => db.close());

    final all = await db.getAllReminders();
    expect(all, hasLength(1));
    expect(all.first.id, equals('r-undated'));
    expect(all.first.someday, isFalse);

    final grouped = groupReminders(all, DateTime(2026, 12, 22, 12, 0));
    expect(grouped.noDate.map((r) => r.id), equals(['r-undated']));
    expect(grouped.someday, isEmpty);

    // Verify v3 journal_entries table was created and works.
    final j = await db.getAllJournalEntries();
    expect(j, isEmpty);
  });
}

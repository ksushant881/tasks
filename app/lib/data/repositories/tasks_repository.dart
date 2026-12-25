import 'package:uuid/uuid.dart';

import '../../domain/habits/default_ticks.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../db/app_database.dart';

/// High-level CRUD operations for reminders and habit entries.
class TasksRepository {
  TasksRepository({required this.db, required this.now, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase db;
  final DateTime Function() now;
  final Uuid _uuid;

  Future<Reminder> createReminder({
    required String title,
    String notes = '',
    String? dueDate,
    String? remindTime,
    bool someday = false,
  }) async {
    final r = Reminder(
      id: _uuid.v4(),
      title: title.trim(),
      notes: notes.trim(),
      dueDate: someday ? null : dueDate,
      remindTime: remindTime,
      someday: someday,
      updatedAt: now().millisecondsSinceEpoch,
      dirty: true,
    );
    await db.upsertReminder(r);
    return r;
  }

  Future<Reminder> updateReminder(Reminder updated) async {
    final r = updated.copyWith(
      updatedAt: now().millisecondsSinceEpoch,
      dirty: true,
    );
    await db.upsertReminder(r);
    return r;
  }

  Future<Reminder> toggleComplete(Reminder reminder) async {
    final nowMs = now().millisecondsSinceEpoch;
    final r = reminder.completedAt == null
        ? reminder.copyWith(completedAt: nowMs, updatedAt: nowMs, dirty: true)
        : reminder.copyWith(
            clearCompletedAt: true,
            updatedAt: nowMs,
            dirty: true,
          );
    await db.upsertReminder(r);
    return r;
  }

  Future<Reminder> softDelete(Reminder reminder) async {
    final nowMs = now().millisecondsSinceEpoch;
    final r = reminder.copyWith(deleted: true, updatedAt: nowMs, dirty: true);
    await db.upsertReminder(r);
    return r;
  }

  Future<Reminder> restore(Reminder reminder) async {
    final nowMs = now().millisecondsSinceEpoch;
    final r = reminder.copyWith(deleted: false, updatedAt: nowMs, dirty: true);
    await db.upsertReminder(r);
    return r;
  }

  Future<HabitEntry> setHabitValue({
    required String date,
    required String habitId,
    required String value,
  }) async {
    final entry = HabitEntry(
      date: date,
      habitId: habitId,
      value: value,
      updatedAt: now().millisecondsSinceEpoch,
      dirty: true,
    );
    await db.upsertHabitEntry(entry);
    return entry;
  }

  /// Ticks today's "No ..." habits that have no entry yet.
  Future<void> fillDefaultTicks() => db.transaction(() async {
    final ticks = defaultTicksForToday(
      habits: await db.getAllHabits(),
      entries: await db.getAllHabitEntries(),
      now: now(),
    );
    for (final e in ticks) {
      await db.upsertHabitEntry(e);
    }
  });

  Future<JournalEntry> createJournalEntry({
    required String kind,
    String text = '',
    String? audioId,
    int? audioSeconds,
  }) async {
    final current = now();
    final ms = current.millisecondsSinceEpoch;
    final entry = JournalEntry(
      id: _uuid.v4(),
      kind: kind,
      date: formatIsoDate(current),
      createdAt: ms,
      text: text.trim(),
      audioId: audioId,
      audioSeconds: audioSeconds,
      transcriptStatus: audioId != null ? 'pending' : 'none',
      updatedAt: ms,
      dirty: true,
    );
    await db.upsertJournalEntry(entry);
    return entry;
  }

  Future<JournalEntry> deleteJournalEntry(JournalEntry entry) async {
    final ms = now().millisecondsSinceEpoch;
    final updated = entry.copyWith(deleted: true, updatedAt: ms, dirty: true);
    await db.upsertJournalEntry(updated);
    return updated;
  }
}

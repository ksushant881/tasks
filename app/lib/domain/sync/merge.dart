import 'models.dart';

/// Merged state produced after applying a [SyncResponse] to local rows.
class MergedSyncState {
  const MergedSyncState({
    required this.cursor,
    required this.reminders,
    required this.habits,
    required this.entries,
    this.journalEntries = const [],
  });

  final int cursor;
  final List<Reminder> reminders;
  final List<Habit> habits;
  final List<HabitEntry> entries;
  final List<JournalEntry> journalEntries;
}

/// Plan produced by "Send everything to the server".
class FullPushPlan {
  const FullPushPlan({
    required this.cursor,
    required this.reminders,
    required this.entries,
    this.journalEntries = const [],
  });

  final int cursor;
  final List<Reminder> reminders;
  final List<HabitEntry> entries;
  final List<JournalEntry> journalEntries;
}

/// Merges a server reminder against a local reminder using last-writer-wins.
/// Ties or server-newer updates clear the local dirty flag.
Reminder mergeReminder(Reminder? local, Reminder server) {
  if (local == null || !local.dirty || server.updatedAt >= local.updatedAt) {
    return server.copyWith(dirty: false);
  }
  return local;
}

/// Merges a server habit entry against a local entry using last-writer-wins.
HabitEntry mergeHabitEntry(HabitEntry? local, HabitEntry server) {
  if (local == null || !local.dirty || server.updatedAt >= local.updatedAt) {
    return server.copyWith(dirty: false);
  }
  return local;
}

/// Merges a server journal entry against a local entry using last-writer-wins.
JournalEntry mergeJournalEntry(JournalEntry? local, JournalEntry server) {
  if (local == null || !local.dirty || server.updatedAt >= local.updatedAt) {
    return server.copyWith(dirty: false);
  }
  return local;
}

/// Applies [response] to [localReminders] and [localEntries], handling
/// `full_resync` tombstone purges while preserving unsynced dirty edits.
MergedSyncState applySyncResponse({
  required List<Reminder> localReminders,
  required List<HabitEntry> localEntries,
  List<JournalEntry> localJournal = const [],
  required SyncResponse response,
}) {
  final reminderMap = <String, Reminder>{};
  if (!response.fullResync) {
    for (final r in localReminders) {
      reminderMap[r.id] = r;
    }
  } else {
    for (final r in localReminders) {
      if (r.dirty) {
        reminderMap[r.id] = r;
      }
    }
  }

  for (final srv in response.reminders) {
    reminderMap[srv.id] = mergeReminder(reminderMap[srv.id], srv);
  }

  final entryMap = <(String, String), HabitEntry>{};
  for (final e in localEntries) {
    entryMap[(e.date, e.habitId)] = e;
  }
  for (final srv in response.habitEntries) {
    final key = (srv.date, srv.habitId);
    entryMap[key] = mergeHabitEntry(entryMap[key], srv);
  }

  final journalMap = <String, JournalEntry>{};
  if (!response.fullResync) {
    for (final j in localJournal) {
      journalMap[j.id] = j;
    }
  } else {
    for (final j in localJournal) {
      if (j.dirty) {
        journalMap[j.id] = j;
      }
    }
  }
  for (final srv in response.journalEntries) {
    journalMap[srv.id] = mergeJournalEntry(journalMap[srv.id], srv);
  }

  return MergedSyncState(
    cursor: response.cursor,
    reminders: reminderMap.values.toList(),
    habits: response.habits,
    entries: entryMap.values.toList(),
    journalEntries: journalMap.values.toList(),
  );
}

/// Resets cursor to 0 and marks all local reminders and habit entries dirty.
FullPushPlan prepareFullPush({
  required List<Reminder> reminders,
  required List<HabitEntry> entries,
  List<JournalEntry> journalEntries = const [],
}) {
  return FullPushPlan(
    cursor: 0,
    reminders: [for (final r in reminders) r.copyWith(dirty: true)],
    entries: [for (final e in entries) e.copyWith(dirty: true)],
    journalEntries: [for (final j in journalEntries) j.copyWith(dirty: true)],
  );
}

/// Computes exponential backoff delay for consecutive sync failures, capped at 15 min.
Duration nextBackoffDelay(int failureCount) {
  final clamped = failureCount < 0 ? 0 : (failureCount > 5 ? 5 : failureCount);
  final seconds = 30 * (1 << clamped);
  final capped = seconds > 900 ? 900 : seconds;
  return Duration(seconds: capped);
}

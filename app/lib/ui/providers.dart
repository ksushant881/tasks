import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';
import '../data/repositories/tasks_repository.dart';
import '../data/settings/app_settings.dart';
import '../data/sync/background_sync.dart';
import '../data/sync/sync_client.dart';
import '../data/sync/sync_service.dart';
import '../domain/claude/claude_usage.dart';
import '../domain/reminders/reminder_groups.dart';
import '../domain/sync/models.dart';
import 'clock_provider.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(openAppDatabase());
  ref.onDispose(() {
    db.close();
  });
  return db;
});

final settingsStoreProvider = Provider<AppSettingsStore>((ref) {
  return AppSettingsStore(ref.watch(databaseProvider));
});

final repositoryProvider = Provider<TasksRepository>((ref) {
  return TasksRepository(
    db: ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  );
});

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(
    db: ref.watch(databaseProvider),
    settings: ref.watch(settingsStoreProvider),
    client: SyncClient(),
    now: ref.watch(clockProvider),
  );
});

final backgroundSyncProvider = Provider<BackgroundSyncScheduler>((ref) {
  return BackgroundSyncScheduler();
});

/// The last widget button that opened the app, as its link.
final widgetLinkProvider = StateProvider<Uri?>((ref) => null);

/// Whether recording is offered at all (`Voice notes` in Settings).
final voiceNotesProvider = FutureProvider<bool>(
  (ref) => ref.watch(settingsStoreProvider).loadVoiceNotes(),
);

final liveRemindersProvider = StreamProvider<List<Reminder>>((ref) {
  return ref.watch(databaseProvider).watchLiveReminders();
});

final groupedRemindersProvider = Provider<AsyncValue<GroupedReminders>>((ref) {
  final now = ref.watch(clockProvider)();
  return ref
      .watch(liveRemindersProvider)
      .whenData((list) => groupReminders(list, now));
});

final activeHabitsProvider = StreamProvider<List<Habit>>((ref) {
  return ref.watch(databaseProvider).watchActiveHabits();
});

final claudeUsageProvider = StreamProvider<ClaudeUsage?>((ref) {
  return ref.watch(databaseProvider).watchClaudeUsage();
});

final habitEntriesProvider = StreamProvider<List<HabitEntry>>((ref) {
  return ref.watch(databaseProvider).watchAllHabitEntries();
});

final liveJournalEntriesProvider = StreamProvider<List<JournalEntry>>((ref) {
  return ref.watch(databaseProvider).watchLiveJournalEntries();
});

final settingsStateProvider = FutureProvider<SettingsState>((ref) {
  return ref.watch(settingsStoreProvider).load();
});

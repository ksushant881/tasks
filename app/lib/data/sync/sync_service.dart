import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../domain/sync/merge.dart';
import '../db/app_database.dart';
import '../notifications/notification_service.dart';
import '../repositories/tasks_repository.dart';
import '../settings/app_settings.dart';
import '../widget/widget_bridge.dart';
import 'sync_client.dart';

/// Coordinates local Drift state, credentials, and HTTP sync with backoff.
class SyncService {
  SyncService({
    required this.db,
    required this.settings,
    required this.client,
    required this.now,
  });

  final AppDatabase db;
  final AppSettingsStore settings;
  final SyncClient client;
  final DateTime Function() now;

  /// Runs a sync cycle if configured and not in backoff (unless [force] is true).
  Future<SyncCallResult> syncNow({bool force = false}) async {
    final repo = TasksRepository(db: db, now: now);
    await repo.fillDefaultTicks();
    final cfg = await settings.load();
    final token = await settings.getToken();
    if (cfg.serverUrl.isEmpty || token == null || token.isEmpty) {
      return const SyncCallResult.error('Server URL or token not configured');
    }

    final nowMs = now().millisecondsSinceEpoch;
    if (!force) {
      final retryAtRaw = await db.getMeta('next_retry_at');
      final retryAt = int.tryParse(retryAtRaw ?? '0') ?? 0;
      if (retryAt > nowMs) {
        return const SyncCallResult.error('Waiting for retry backoff');
      }
    }

    final cursor = await db.getCursor();
    final dirtyReminders = await db.getDirtyReminders();
    final dirtyEntries = await db.getDirtyHabitEntries();
    final dirtyJournal = await db.getDirtyJournalEntries();

    Directory? audioDir;
    try {
      final docs = await getApplicationDocumentsDirectory();
      audioDir = Directory('${docs.path}/journal_audio');
    } on Object {
      // Unavailable in pure unit tests without path_provider binding.
    }

    final readyJournal = <dynamic>[];
    for (final j in dirtyJournal) {
      if (j.audioId != null &&
          j.transcriptStatus == 'pending' &&
          audioDir != null) {
        final f = File('${audioDir.path}/${j.audioId}.m4a');
        if (await f.exists()) {
          final ok = await client.uploadAudio(
            baseUrl: cfg.serverUrl,
            token: token,
            audioId: j.audioId!,
            file: f,
          );
          if (!ok) continue; // Keep dirty; retry next sync.
        }
      }
      readyJournal.add(j);
    }

    final result = await client.sync(
      baseUrl: cfg.serverUrl,
      token: token,
      since: cursor,
      reminders: dirtyReminders,
      habitEntries: dirtyEntries,
      journalEntries: readyJournal.cast(),
    );

    if (result.isOk) {
      await db.applySyncResult(result.response!);
      // A habit that just arrived; its tick goes out with the next sync.
      await repo.fillDefaultTicks();
      if (audioDir != null && await audioDir.exists()) {
        final allJournal = await db.getAllJournalEntries();
        const sevenDaysMs = 7 * 24 * 60 * 60 * 1000;
        for (final j in allJournal) {
          if (j.audioId != null &&
              j.transcriptStatus == 'done' &&
              nowMs - j.updatedAt >= sevenDaysMs) {
            final f = File('${audioDir.path}/${j.audioId}.m4a');
            if (await f.exists()) {
              await f.delete();
            }
          }
        }
      }
      await db.setMeta('last_sync_at', nowMs.toString());
      await db.setMeta('failure_count', '0');
      await db.setMeta('next_retry_at', '0');
      await db.deleteMeta('last_sync_error');
      await db.deleteMeta('auth_error');
      try {
        await WidgetBridge.pushSnapshot(db: db, settings: settings, now: now);
      } on Object {
        // Ignored in tests or isolates without HomeWidget channel.
      }
      try {
        await NotificationService().rebuildAlarms(
          db: db,
          settingsStore: settings,
          now: now,
        );
      } on Object {
        // Ignored in tests or isolates without notification channel.
      }
      return result;
    }

    final prevFailures =
        int.tryParse(await db.getMeta('failure_count') ?? '0') ?? 0;
    final delay = nextBackoffDelay(prevFailures);
    await db.setMeta('failure_count', (prevFailures + 1).toString());
    await db.setMeta(
      'next_retry_at',
      (nowMs + delay.inMilliseconds).toString(),
    );
    await db.setMeta('last_sync_error', result.errorMessage ?? 'Sync error');
    if (result.isUnauthorized) {
      await db.setMeta('auth_error', '401');
    } else {
      await db.deleteMeta('auth_error');
    }
    return result;
  }

  /// Resets cursor and marks all local rows dirty, then immediately syncs.
  Future<SyncCallResult> sendEverything() async {
    await db.markAllDirtyForFullPush();
    return syncNow(force: true);
  }
}

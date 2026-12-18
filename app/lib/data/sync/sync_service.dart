import '../../domain/sync/merge.dart';
import '../db/app_database.dart';
import '../notifications/notification_service.dart';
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

    final result = await client.sync(
      baseUrl: cfg.serverUrl,
      token: token,
      since: cursor,
      reminders: dirtyReminders,
      habitEntries: dirtyEntries,
    );

    if (result.isOk) {
      await db.applySyncResult(result.response!);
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

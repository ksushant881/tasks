import 'package:workmanager/workmanager.dart';

import '../../core/clock.dart';
import '../../core/platform.dart';
import '../db/app_database.dart';
import '../settings/app_settings.dart';
import 'sync_client.dart';
import 'sync_service.dart';

const String periodicSyncTask = 'dev.selfhostit.tasks.periodic_sync';
const String immediateSyncTask = 'dev.selfhostit.tasks.immediate_sync';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    final db = AppDatabase(openAppDatabase());
    try {
      final settings = AppSettingsStore(db);
      final service = SyncService(
        db: db,
        settings: settings,
        client: SyncClient(),
        now: systemNow,
      );
      final res = await service.syncNow();
      return res.isOk || res.isUnauthorized;
    } finally {
      await db.close();
    }
  });
}

/// Schedules periodic (15 min) and one-off WorkManager sync jobs.
class BackgroundSyncScheduler {
  Future<void> initialize() async {
    await Workmanager().initialize(callbackDispatcher);
    final periodicId = isIOS
        ? await iosNative.invokeMethod<String>('periodicSyncTask') ??
              periodicSyncTask
        : periodicSyncTask;
    await Workmanager().registerPeriodicTask(
      periodicId,
      periodicSyncTask,
      frequency: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  Future<void> triggerImmediateSync() async {
    await Workmanager().registerOneOffTask(
      immediateSyncTask,
      immediateSyncTask,
      existingWorkPolicy: ExistingWorkPolicy.replace,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}

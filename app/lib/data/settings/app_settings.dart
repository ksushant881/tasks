import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../db/app_database.dart';

/// Snapshot of user-configurable app settings.
class SettingsState {
  const SettingsState({
    required this.serverUrl,
    required this.hasToken,
    required this.defaultReminderTime,
    required this.eveningNudgeEnabled,
    required this.eveningNudgeTime,
    required this.morningWeightNudgeEnabled,
    required this.morningWeightNudgeTime,
    this.lastSyncAt,
    this.lastSyncError,
    this.authError = false,
    this.exactAlarmsDenied = false,
  });

  final String serverUrl;
  final bool hasToken;
  final String defaultReminderTime;
  final bool eveningNudgeEnabled;
  final String eveningNudgeTime;
  final bool morningWeightNudgeEnabled;
  final String morningWeightNudgeTime;
  final int? lastSyncAt;
  final String? lastSyncError;
  final bool authError;
  final bool exactAlarmsDenied;
}

/// Manages bearer token in Android Keystore and non-secret preferences in Drift.
class AppSettingsStore {
  AppSettingsStore(this._db, [FlutterSecureStorage? secureStorage])
    : _storage =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  static const _tokenKey = 'tasks_bearer_token';
  static const _serverUrlKey = 'server_url';
  static const _defaultReminderTimeKey = 'default_reminder_time';
  static const _eveningNudgeEnabledKey = 'evening_nudge_enabled';
  static const _eveningNudgeTimeKey = 'evening_nudge_time';
  static const _morningWeightEnabledKey = 'morning_weight_enabled';
  static const _morningWeightTimeKey = 'morning_weight_time';

  final AppDatabase _db;
  final FlutterSecureStorage _storage;

  Future<String?> getToken() => _storage.read(key: _tokenKey);

  Future<void> setToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await _storage.delete(key: _tokenKey);
    } else {
      await _storage.write(key: _tokenKey, value: trimmed);
    }
  }

  Future<void> setServerUrl(String url) =>
      _db.setMeta(_serverUrlKey, url.trim());

  Future<void> setDefaultReminderTime(String hhmm) =>
      _db.setMeta(_defaultReminderTimeKey, hhmm);

  Future<void> setEveningNudge({
    required bool enabled,
    required String time,
  }) async {
    await _db.setMeta(_eveningNudgeEnabledKey, enabled.toString());
    await _db.setMeta(_eveningNudgeTimeKey, time);
  }

  Future<void> setMorningWeightNudge({
    required bool enabled,
    required String time,
  }) async {
    await _db.setMeta(_morningWeightEnabledKey, enabled.toString());
    await _db.setMeta(_morningWeightTimeKey, time);
  }

  Future<SettingsState> load() async {
    final token = await getToken();
    final serverUrl = await _db.getMeta(_serverUrlKey) ?? '';
    final defaultTime = await _db.getMeta(_defaultReminderTimeKey) ?? '09:00';
    final eveningEnabled =
        (await _db.getMeta(_eveningNudgeEnabledKey)) != 'false';
    final eveningTime = await _db.getMeta(_eveningNudgeTimeKey) ?? '21:30';
    final morningEnabled =
        (await _db.getMeta(_morningWeightEnabledKey)) != 'false';
    final morningTime = await _db.getMeta(_morningWeightTimeKey) ?? '08:00';
    final lastSyncRaw = await _db.getMeta('last_sync_at');
    final lastErr = await _db.getMeta('last_sync_error');
    final authErr = (await _db.getMeta('auth_error')) == '401';
    final exactDenied = (await _db.getMeta('exact_alarms_denied')) == '1';

    return SettingsState(
      serverUrl: serverUrl,
      hasToken: token != null && token.isNotEmpty,
      defaultReminderTime: defaultTime,
      eveningNudgeEnabled: eveningEnabled,
      eveningNudgeTime: eveningTime,
      morningWeightNudgeEnabled: morningEnabled,
      morningWeightNudgeTime: morningTime,
      lastSyncAt: int.tryParse(lastSyncRaw ?? ''),
      lastSyncError: lastErr,
      authError: authErr,
      exactAlarmsDenied: exactDenied,
    );
  }
}

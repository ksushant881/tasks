import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/wake/wake_rules.dart';
import '../db/app_database.dart';

/// Snapshot of user-configurable app settings.
class SettingsState {
  const SettingsState({
    required this.serverUrl,
    required this.hasToken,
    required this.defaultReminderTime,
    required this.eveningNudgeEnabled,
    this.voiceNotes = true,
    required this.eveningNudgeTime,
    required this.morningWeightNudgeEnabled,
    required this.morningWeightNudgeTime,
    this.lastSyncAt,
    this.lastSyncError,
    this.authError = false,
    this.exactAlarmsDenied = false,
    this.wakeEnabled = false,
    this.wakeHabitId,
    this.wakeGoalTime = '06:30',
    this.wakeRamp,
    this.wakeGraceMinutes = 15,
    this.wakeSleepMinutes = 480,
  });

  final String serverUrl;
  final bool hasToken;
  final String defaultReminderTime;
  final bool eveningNudgeEnabled;

  /// Off for someone without a laptop that transcribes recordings.
  final bool voiceNotes;
  final String eveningNudgeTime;
  final bool morningWeightNudgeEnabled;
  final String morningWeightNudgeTime;
  final int? lastSyncAt;
  final String? lastSyncError;
  final bool authError;
  final bool exactAlarmsDenied;
  final bool wakeEnabled;
  final String? wakeHabitId;
  final String wakeGoalTime;
  final WakeRamp? wakeRamp;
  final int wakeGraceMinutes;
  final int wakeSleepMinutes;

  WakeSettings get wake => WakeSettings(
    enabled: wakeEnabled,
    habitId: wakeHabitId,
    goalTime: wakeGoalTime,
    ramp: wakeRamp,
    graceMinutes: wakeGraceMinutes,
    sleepMinutes: wakeSleepMinutes,
  );
}

/// Wake-up goal preferences stored in Drift (no Keystore access needed).
class WakeSettings {
  const WakeSettings({
    this.enabled = false,
    this.habitId,
    this.goalTime = '06:30',
    this.ramp,
    this.graceMinutes = 15,
    this.sleepMinutes = 480,
  });

  final bool enabled;
  final String? habitId;

  /// The goal, or the first goal when [ramp] moves it.
  final String goalTime;
  final WakeRamp? ramp;
  final int graceMinutes;
  final int sleepMinutes;

  String goalFor(DateTime day) =>
      wakeGoalForDay(startTime: goalTime, day: day, ramp: ramp);

  /// Nullable fields are passed as functions, so they can be set to null.
  WakeSettings copyWith({
    bool? enabled,
    String? Function()? habitId,
    String? goalTime,
    WakeRamp? Function()? ramp,
    int? graceMinutes,
    int? sleepMinutes,
  }) => WakeSettings(
    enabled: enabled ?? this.enabled,
    habitId: habitId == null ? this.habitId : habitId(),
    goalTime: goalTime ?? this.goalTime,
    ramp: ramp == null ? this.ramp : ramp(),
    graceMinutes: graceMinutes ?? this.graceMinutes,
    sleepMinutes: sleepMinutes ?? this.sleepMinutes,
  );
}

/// Manages bearer token in Android Keystore and non-secret preferences in Drift.
class AppSettingsStore {
  AppSettingsStore(this._db, [FlutterSecureStorage? secureStorage])
    : _storage =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            // Background sync also runs while the phone is locked.
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  static const _tokenKey = 'tasks_bearer_token';
  static const _serverUrlKey = 'server_url';
  static const _defaultReminderTimeKey = 'default_reminder_time';
  static const _voiceNotesKey = 'voice_notes';
  static const _eveningNudgeEnabledKey = 'evening_nudge_enabled';
  static const _eveningNudgeTimeKey = 'evening_nudge_time';
  static const _morningWeightEnabledKey = 'morning_weight_enabled';
  static const _morningWeightTimeKey = 'morning_weight_time';
  static const _wakeEnabledKey = 'wake_enabled';
  static const _wakeHabitIdKey = 'wake_habit_id';
  static const _wakeGoalTimeKey = 'wake_goal_time';
  static const _wakeRampKey = 'wake_ramp';
  static const _wakeGraceMinutesKey = 'wake_grace_minutes';
  static const _wakeSleepMinutesKey = 'wake_sleep_minutes';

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

  Future<void> setVoiceNotes(bool on) =>
      _db.setMeta(_voiceNotesKey, on.toString());

  Future<bool> loadVoiceNotes() async =>
      (await _db.getMeta(_voiceNotesKey)) != 'false';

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

  Future<void> setWakeSettings(WakeSettings w) async {
    await _db.setMeta(_wakeEnabledKey, w.enabled.toString());
    await _db.setMeta(_wakeHabitIdKey, w.habitId ?? '');
    await _db.setMeta(_wakeGoalTimeKey, w.goalTime);
    await _db.setMeta(_wakeRampKey, w.ramp?.encode() ?? '');
    await _db.setMeta(_wakeGraceMinutesKey, w.graceMinutes.toString());
    await _db.setMeta(_wakeSleepMinutesKey, w.sleepMinutes.toString());
  }

  Future<WakeSettings> loadWakeSettings() async {
    final wakeEnabled = (await _db.getMeta(_wakeEnabledKey)) == 'true';
    final wakeHabitRaw = await _db.getMeta(_wakeHabitIdKey);
    final wakeHabitId = (wakeHabitRaw == null || wakeHabitRaw.isEmpty)
        ? null
        : wakeHabitRaw;
    final wakeGoalTime = await _db.getMeta(_wakeGoalTimeKey) ?? '06:30';
    final wakeGraceMinutes =
        int.tryParse(await _db.getMeta(_wakeGraceMinutesKey) ?? '') ?? 15;
    final wakeSleepMinutes =
        int.tryParse(await _db.getMeta(_wakeSleepMinutesKey) ?? '') ?? 480;
    return WakeSettings(
      enabled: wakeEnabled,
      habitId: wakeHabitId,
      goalTime: wakeGoalTime,
      ramp: WakeRamp.parse(await _db.getMeta(_wakeRampKey)),
      graceMinutes: wakeGraceMinutes,
      sleepMinutes: wakeSleepMinutes,
    );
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
    final wake = await loadWakeSettings();

    return SettingsState(
      serverUrl: serverUrl,
      hasToken: token != null && token.isNotEmpty,
      defaultReminderTime: defaultTime,
      eveningNudgeEnabled: eveningEnabled,
      voiceNotes: await loadVoiceNotes(),
      eveningNudgeTime: eveningTime,
      morningWeightNudgeEnabled: morningEnabled,
      morningWeightNudgeTime: morningTime,
      lastSyncAt: int.tryParse(lastSyncRaw ?? ''),
      lastSyncError: lastErr,
      authError: authErr,
      exactAlarmsDenied: exactDenied,
      wakeEnabled: wake.enabled,
      wakeHabitId: wake.habitId,
      wakeGoalTime: wake.goalTime,
      wakeRamp: wake.ramp,
      wakeGraceMinutes: wake.graceMinutes,
      wakeSleepMinutes: wake.sleepMinutes,
    );
  }
}

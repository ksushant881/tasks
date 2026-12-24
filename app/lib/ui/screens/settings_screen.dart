import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../data/notifications/notification_service.dart';
import '../../data/settings/app_settings.dart';
import '../../data/widget/widget_bridge.dart';
import '../../domain/sync/models.dart';
import '../../domain/wake/wake_rules.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/labeled_field.dart';
import '../widgets/snackbar_helper.dart';

/// Settings screen for server URL, bearer token, sync controls, and nudges.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _urlCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  bool _initialized = false;
  bool _editingToken = false;
  bool _syncing = false;

  @override
  void dispose() {
    _urlCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveConnection() async {
    final store = ref.read(settingsStoreProvider);
    await store.setServerUrl(_urlCtrl.text);
    if (_editingToken || _tokenCtrl.text.trim().isNotEmpty) {
      await store.setToken(_tokenCtrl.text);
      _tokenCtrl.clear();
      setState(() => _editingToken = false);
    }
    ref.invalidate(settingsStateProvider);
    if (!mounted) return;
    showAppSnackBar(context, 'Connection settings saved');
  }

  Future<void> _syncNow() async {
    final svc = ref.read(syncServiceProvider);
    setState(() => _syncing = true);
    final res = await svc.syncNow(force: true);
    ref.invalidate(settingsStateProvider);
    if (!mounted) return;
    setState(() => _syncing = false);
    showAppSnackBar(
      context,
      res.isOk ? 'Sync complete' : (res.errorMessage ?? 'Sync failed'),
    );
  }

  Future<void> _sendEverything() async {
    final svc = ref.read(syncServiceProvider);
    setState(() => _syncing = true);
    final res = await svc.sendEverything();
    ref.invalidate(settingsStateProvider);
    if (!mounted) return;
    setState(() => _syncing = false);
    showAppSnackBar(
      context,
      res.isOk
          ? 'Sent everything to the server'
          : (res.errorMessage ?? 'Full push failed'),
    );
  }

  Future<void> _saveWake({
    required bool enabled,
    required String? habitId,
    required String goalTime,
    required int graceMinutes,
    required int sleepMinutes,
  }) async {
    final store = ref.read(settingsStoreProvider);
    await store.setWakeSettings(
      enabled: enabled,
      habitId: habitId,
      goalTime: goalTime,
      graceMinutes: graceMinutes,
      sleepMinutes: sleepMinutes,
    );
    ref.invalidate(settingsStateProvider);
    final db = ref.read(databaseProvider);
    final now = ref.read(clockProvider);
    try {
      await NotificationService().rebuildAlarms(
        db: db,
        settingsStore: store,
        now: now,
      );
    } on Object {
      // Ignored in tests without platform notification channel.
    }
    try {
      await WidgetBridge.pushSnapshot(db: db, settings: store, now: now);
    } on Object {
      // Ignored in tests without HomeWidget channel.
    }
  }

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(settingsStateProvider);
    final habits =
        ref.watch(activeHabitsProvider).valueOrNull ?? const <Habit>[];

    return stateAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (cfg) {
        if (!_initialized) {
          _urlCtrl.text = cfg.serverUrl;
          _initialized = true;
        }

        final lastSyncText = cfg.lastSyncAt != null
            ? DateFormat('yyyy-MM-dd HH:mm')
                  .format(DateTime.fromMillisecondsSinceEpoch(cfg.lastSyncAt!))
            : 'Never';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (cfg.authError)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Unauthorized (401): update your device token below.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            if (cfg.exactAlarmsDenied && !isIOS)
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Exact alarms are disabled; reminders may fire a few minutes late.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            LabeledField(
              label: 'Server URL',
              controller: _urlCtrl,
              hintText: 'https://tasks.selfhostit.dev',
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 16),
            if (cfg.hasToken && !_editingToken)
              Row(
                children: [
                  const Expanded(child: Text('Device token: set')),
                  TextButton(
                    onPressed: () => setState(() => _editingToken = true),
                    child: const Text('Replace token'),
                  ),
                ],
              )
            else
              LabeledField(
                label: 'Device bearer token',
                controller: _tokenCtrl,
                hintText: 'Paste token once',
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton(
                  onPressed: _saveConnection,
                  child: const Text('Save'),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: _syncing ? null : _syncNow,
                  child: Text(_syncing ? 'Syncing...' : 'Sync now'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Last sync: $lastSyncText'),
            if (cfg.lastSyncError != null) ...[
              const SizedBox(height: 4),
              Text(
                cfg.lastSyncError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _syncing ? null : _sendEverything,
              child: const Text('Send everything to the server'),
            ),
            const Divider(height: 32),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Default reminder time'),
              subtitle: Text(cfg.defaultReminderTime),
              trailing: const Icon(Icons.access_time),
              onTap: () async {
                final store = ref.read(settingsStoreProvider);
                final picked = await showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 9, minute: 0),
                );
                if (picked == null) return;
                final hhmm =
                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                await store.setDefaultReminderTime(hhmm);
                ref.invalidate(settingsStateProvider);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Evening habit nudge'),
              subtitle: Text(cfg.eveningNudgeTime),
              value: cfg.eveningNudgeEnabled,
              onChanged: (v) async {
                final store = ref.read(settingsStoreProvider);
                await store.setEveningNudge(
                  enabled: v,
                  time: cfg.eveningNudgeTime,
                );
                ref.invalidate(settingsStateProvider);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Morning weight reminder'),
              subtitle: Text(cfg.morningWeightNudgeTime),
              value: cfg.morningWeightNudgeEnabled,
              onChanged: (v) async {
                final store = ref.read(settingsStoreProvider);
                await store.setMorningWeightNudge(
                  enabled: v,
                  time: cfg.morningWeightNudgeTime,
                );
                ref.invalidate(settingsStateProvider);
              },
            ),
            const Divider(height: 32),
            _WakeUpSettingsSection(cfg: cfg, habits: habits, onSave: _saveWake),
            const Divider(height: 32),
            if (!isIOS)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Add widget to home screen'),
                subtitle: const Text('Pin the Tasks widget on your launcher'),
                trailing: const Icon(Icons.widgets_outlined),
                onTap: () async {
                  await WidgetBridge.requestPinWidget();
                  if (!context.mounted) return;
                  showAppSnackBar(context, 'Widget pin requested');
                },
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Open-source licences'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(context: context),
            ),
          ],
        );
      },
    );
  }
}

class _WakeUpSettingsSection extends StatelessWidget {
  const _WakeUpSettingsSection({
    required this.cfg,
    required this.habits,
    required this.onSave,
  });

  final SettingsState cfg;
  final List<Habit> habits;
  final Future<void> Function({
    required bool enabled,
    required String? habitId,
    required String goalTime,
    required int graceMinutes,
    required int sleepMinutes,
  })
  onSave;

  static const _graceChoices = [0, 10, 15, 30];
  static const _sleepChoices = [360, 390, 420, 450, 480, 510, 540];

  @override
  Widget build(BuildContext context) {
    final checkHabits = habits
        .where((h) => h.active && h.kind == 'check')
        .toList();
    final selectedHabitId = checkHabits.any((h) => h.id == cfg.wakeHabitId)
        ? cfg.wakeHabitId
        : null;
    final active = isWakeFeatureActive(
      enabled: cfg.wakeEnabled,
      wakeHabitId: selectedHabitId,
      habits: habits,
    );
    final bed = computeBedtime(
      goalTime: cfg.wakeGoalTime,
      sleepMinutes: cfg.wakeSleepMinutes,
    );
    final bedText = formatHm(bed.bedtimeHour, bed.bedtimeMinute);
    final remText = formatHm(bed.reminderHour, bed.reminderMinute);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Wake-up', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Wake-up goal'),
          subtitle: Text(
            active
                ? 'Active'
                : (cfg.wakeEnabled ? 'Pick a wake habit below' : 'Off'),
          ),
          value: cfg.wakeEnabled,
          onChanged: (v) => onSave(
            enabled: v,
            habitId: selectedHabitId,
            goalTime: cfg.wakeGoalTime,
            graceMinutes: cfg.wakeGraceMinutes,
            sleepMinutes: cfg.wakeSleepMinutes,
          ),
        ),
        DropdownButtonFormField<String?>(
          initialValue: selectedHabitId,
          decoration: const InputDecoration(
            labelText: 'Wake habit',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('None')),
            for (final h in checkHabits)
              DropdownMenuItem<String?>(value: h.id, child: Text(h.name)),
          ],
          onChanged: (v) => onSave(
            enabled: cfg.wakeEnabled,
            habitId: v,
            goalTime: cfg.wakeGoalTime,
            graceMinutes: cfg.wakeGraceMinutes,
            sleepMinutes: cfg.wakeSleepMinutes,
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Wake goal'),
          subtitle: Text(cfg.wakeGoalTime),
          trailing: const Icon(Icons.access_time),
          onTap: () async {
            final (gh, gm) = parseHmOrDefault(cfg.wakeGoalTime);
            final picked = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: gh, minute: gm),
            );
            if (picked == null) return;
            await onSave(
              enabled: cfg.wakeEnabled,
              habitId: selectedHabitId,
              goalTime: formatHm(picked.hour, picked.minute),
              graceMinutes: cfg.wakeGraceMinutes,
              sleepMinutes: cfg.wakeSleepMinutes,
            );
          },
        ),
        DropdownButtonFormField<int>(
          initialValue: _graceChoices.contains(cfg.wakeGraceMinutes)
              ? cfg.wakeGraceMinutes
              : 15,
          decoration: const InputDecoration(
            labelText: 'Grace window',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final g in _graceChoices)
              DropdownMenuItem<int>(value: g, child: Text('$g min')),
          ],
          onChanged: (v) {
            if (v == null) return;
            onSave(
              enabled: cfg.wakeEnabled,
              habitId: selectedHabitId,
              goalTime: cfg.wakeGoalTime,
              graceMinutes: v,
              sleepMinutes: cfg.wakeSleepMinutes,
            );
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _sleepChoices.contains(cfg.wakeSleepMinutes)
              ? cfg.wakeSleepMinutes
              : 480,
          decoration: const InputDecoration(
            labelText: 'Sleep length',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final s in _sleepChoices)
              DropdownMenuItem<int>(
                value: s,
                child: Text(s % 60 == 0 ? '${s ~/ 60} h' : '${s ~/ 60} h 30 m'),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            onSave(
              enabled: cfg.wakeEnabled,
              habitId: selectedHabitId,
              goalTime: cfg.wakeGoalTime,
              graceMinutes: cfg.wakeGraceMinutes,
              sleepMinutes: v,
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          'Bedtime $bedText, reminder $remText',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

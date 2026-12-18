import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/widget/widget_bridge.dart';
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

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(settingsStateProvider);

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
            if (cfg.exactAlarmsDenied)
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

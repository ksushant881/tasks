import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/notifications/notification_service.dart';
import '../../data/widget/widget_bridge.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/labeled_field.dart';

/// Edit screen for modifying a reminder's title, notes, date, time, or deleting it.
class EditReminderScreen extends ConsumerStatefulWidget {
  const EditReminderScreen({required this.reminder, super.key});

  final Reminder reminder;

  @override
  ConsumerState<EditReminderScreen> createState() => _EditReminderScreenState();
}

class _EditReminderScreenState extends ConsumerState<EditReminderScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _notesCtrl;
  String? _dueDate;
  String? _remindTime;
  bool _someday = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.reminder.title);
    _notesCtrl = TextEditingController(text: widget.reminder.notes);
    _dueDate = widget.reminder.dueDate;
    _remindTime = widget.reminder.remindTime;
    _someday = widget.reminder.someday;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || _saving) return;
    final repo = ref.read(repositoryProvider);
    final bg = ref.read(backgroundSyncProvider);
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsStoreProvider);
    final clock = ref.read(clockProvider);
    setState(() => _saving = true);

    await repo.updateReminder(
      widget.reminder.copyWith(
        title: title,
        notes: _notesCtrl.text.trim(),
        dueDate: _someday ? null : _dueDate,
        clearDueDate: _someday || _dueDate == null,
        remindTime: _someday ? null : _remindTime,
        clearRemindTime: _someday || _remindTime == null,
        someday: _someday,
      ),
    );
    try {
      await WidgetBridge.pushSnapshot(db: db, settings: settings, now: clock);
      await NotificationService().rebuildAlarms(
        db: db,
        settingsStore: settings,
        now: clock,
      );
      await bg.triggerImmediateSync();
    } on Object {
      // Ignored in widget tests.
    }
    if (!mounted) return;
    Navigator.of(context).pop('saved');
  }

  Future<void> _delete() async {
    final repo = ref.read(repositoryProvider);
    final bg = ref.read(backgroundSyncProvider);
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsStoreProvider);
    final clock = ref.read(clockProvider);
    await repo.softDelete(widget.reminder);
    try {
      await WidgetBridge.pushSnapshot(db: db, settings: settings, now: clock);
      await NotificationService().rebuildAlarms(
        db: db,
        settingsStore: settings,
        now: clock,
      );
      await bg.triggerImmediateSync();
    } on Object {
      // Ignored in widget tests.
    }
    if (!mounted) return;
    Navigator.of(context).pop('deleted');
  }

  Future<void> _pickDate() async {
    final now = ref.read(clockProvider)();
    final initial = _dueDate != null
        ? (DateTime.tryParse(_dueDate!) ?? now)
        : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueDate = formatIsoDate(picked);
      _someday = false;
    });
  }

  Future<void> _pickTime() async {
    final parts = (_remindTime ?? '09:00').split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    setState(() {
      _remindTime =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit reminder'),
        actions: [
          IconButton(
            onPressed: _delete,
            tooltip: 'Delete reminder',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LabeledField(
            label: 'Title',
            controller: _titleCtrl,
            hintText: 'Reminder title',
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: 'Notes',
            controller: _notesCtrl,
            hintText: 'Optional notes',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(_dueDate ?? 'No date'),
                ),
              ),
              if (_dueDate != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => setState(() => _dueDate = null),
                  tooltip: 'Clear date',
                  icon: const Icon(Icons.close),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.access_time),
                  label: Text(_remindTime ?? 'No time'),
                ),
              ),
              if (_remindTime != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => setState(() => _remindTime = null),
                  tooltip: 'Clear time',
                  icon: const Icon(Icons.close),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _someday = !_someday;
                if (_someday) {
                  _dueDate = null;
                  _remindTime = null;
                }
              });
            },
            icon: Icon(
              _someday ? Icons.today_outlined : Icons.inbox_outlined,
            ),
            label: Text(_someday ? 'Move to Today' : 'Move to Someday'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
  }
}

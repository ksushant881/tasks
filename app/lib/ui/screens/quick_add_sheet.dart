import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/notifications/notification_service.dart';
import '../../data/widget/widget_bridge.dart';
import '../../domain/dateparse/date_parser.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../clock_provider.dart';
import '../providers.dart';

class _HighlightController extends TextEditingController {
  int? highlightStart;
  int? highlightEnd;
  Color? highlightColor;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final s = highlightStart;
    final e = highlightEnd;
    if (s == null || e == null || s < 0 || e > text.length || s >= e) {
      return TextSpan(text: text, style: style);
    }
    final accent = (highlightColor ?? Theme.of(context).colorScheme.primary)
        .withValues(alpha: 0.22);
    return TextSpan(
      style: style,
      children: [
        if (s > 0) TextSpan(text: text.substring(0, s)),
        TextSpan(
          text: text.substring(s, e),
          style: TextStyle(backgroundColor: accent),
        ),
        if (e < text.length) TextSpan(text: text.substring(e)),
      ],
    );
  }
}

/// Bottom sheet for quick reminder entry with live natural-language date parsing.
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.onSaved});

  final VoidCallback? onSaved;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _controller = _HighlightController();
  String? _overrideDueDate;
  String? _overrideTime;
  bool _clearedDate = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {});
  }

  Future<void> _pickDateTime(String? currentDue, String? currentTime) async {
    final now = ref.read(clockProvider)();
    final initialDate = currentDue != null
        ? (DateTime.tryParse(currentDue) ?? now)
        : now;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (pickedDate == null || !mounted) return;
    setState(() {
      _clearedDate = false;
      _overrideDueDate = formatIsoDate(pickedDate);
      _overrideTime = currentTime;
    });
  }

  Future<void> _save(
    ParseResult parsed,
    String? dueDate,
    String? time,
    bool isSomeday,
  ) async {
    if (parsed.title.isEmpty || _saving) return;
    final repo = ref.read(repositoryProvider);
    final bg = ref.read(backgroundSyncProvider);
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsStoreProvider);
    final clock = ref.read(clockProvider);
    setState(() => _saving = true);

    await repo.createReminder(
      title: parsed.title,
      dueDate: isSomeday ? null : dueDate,
      remindTime: isSomeday ? null : time,
      someday: isSomeday,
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
      // WorkManager/platform channels unavailable in unit/widget test bindings.
    }
    if (!mounted) return;
    widget.onSaved?.call();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final parsed = parseDate(_controller.text, now);
    final dueDate = _clearedDate ? null : (_overrideDueDate ?? parsed.dueDate);
    final remindTime = _clearedDate
        ? null
        : (_overrideTime ?? parsed.remindTime);
    final isSomeday =
        !_clearedDate &&
        _overrideDueDate == null &&
        dueDate == null &&
        parsed.someday;

    _controller.highlightStart = _clearedDate ? null : parsed.matchStart;
    _controller.highlightEnd = _clearedDate ? null : parsed.matchEnd;
    _controller.highlightColor = Theme.of(context).colorScheme.primary;

    final chipLabel = _formatChipLabel(dueDate, remindTime, isSomeday);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'New reminder',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                hintText: 'Pay rent tomorrow at 5pm',
                floatingLabelBehavior: FloatingLabelBehavior.never,
              ),
              onSubmitted: (_) => _save(parsed, dueDate, remindTime, isSomeday),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (chipLabel != null)
                  InputChip(
                    avatar: const Icon(Icons.event, size: 18),
                    label: Text(chipLabel),
                    onPressed: () => _pickDateTime(dueDate, remindTime),
                    onDeleted: () {
                      setState(() {
                        _clearedDate = true;
                        _overrideDueDate = null;
                        _overrideTime = null;
                      });
                    },
                  )
                else
                  ActionChip(
                    avatar: const Icon(Icons.event_outlined, size: 18),
                    label: const Text('Add date'),
                    onPressed: () => _pickDateTime(null, null),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: parsed.title.isEmpty || _saving
                      ? null
                      : () => _save(parsed, dueDate, remindTime, isSomeday),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _formatChipLabel(
    String? dueDate,
    String? remindTime,
    bool isSomeday,
  ) {
    if (isSomeday) return 'Someday';
    if (dueDate == null && remindTime == null) return null;
    if (dueDate == null) return remindTime;
    final dt = DateTime.tryParse(dueDate);
    final dateText = dt != null ? DateFormat('EEE d MMM').format(dt) : dueDate;
    if (remindTime == null) return dateText;
    return '$dateText, $remindTime';
  }
}

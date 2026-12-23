import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/widget/widget_bridge.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/weight_dialog.dart';

/// Habits screen with today's large habit cards and a 7-day history grid.
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final todayStr = formatIsoDate(now);
    final habitsAsync = ref.watch(activeHabitsProvider);
    final entriesAsync = ref.watch(habitEntriesProvider);

    return habitsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (habits) {
        if (habits.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No habits synced yet. Sync with the server first.'),
            ),
          );
        }
        final entries = entriesAsync.valueOrNull ?? const <HabitEntry>[];
        final lookup = <(String, String), String>{
          for (final e in entries) (e.date, e.habitId): e.value,
        };
        final days = [
          for (var i = 6; i >= 0; i--) now.subtract(Duration(days: i)),
        ];

        final marks = assignShortLabels(habits);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            Text(
              "Today's habits",
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final h in habits)
              _TodayHabitCard(
                habit: h,
                mark: marks[h.id] ?? h.effectiveShortLabel,
                todayStr: todayStr,
                value: lookup[(todayStr, h.id)] ?? '',
                allEntries: entries,
              ),
            const SizedBox(height: 20),
            Text('Last 7 days', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _SevenDayGrid(habits: habits, days: days, lookup: lookup),
          ],
        );
      },
    );
  }
}

class _TodayHabitCard extends ConsumerWidget {
  const _TodayHabitCard({
    required this.habit,
    required this.mark,
    required this.todayStr,
    required this.value,
    required this.allEntries,
  });

  final Habit habit;
  final String mark;
  final String todayStr;
  final String value;
  final List<HabitEntry> allEntries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDone = habit.kind == 'number' ? value.isNotEmpty : value == 'x';
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: GestureDetector(
          onTap: () => _editShortLabel(context, ref),
          child: CircleAvatar(
            backgroundColor: isDone
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest,
            child: Text(
              mark,
              style: TextStyle(
                color: isDone
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        title: Text(habit.name),
        subtitle: habit.kind == 'number'
            ? Text(value.isNotEmpty ? '$value kg' : 'Tap to log')
            : Text(isDone ? 'Done' : 'Not ticked'),
        trailing: habit.kind == 'number'
            ? const Icon(Icons.edit_outlined)
            : Icon(
                isDone ? Icons.check_circle : Icons.radio_button_unchecked,
                color: isDone ? scheme.primary : scheme.onSurfaceVariant,
              ),
        onTap: () async {
          final repo = ref.read(repositoryProvider);
          final bg = ref.read(backgroundSyncProvider);
          if (habit.kind == 'number') {
            final recent = allEntries
                .where((e) => e.habitId == habit.id)
                .map((e) => double.tryParse(e.value))
                .whereType<double>()
                .take(7)
                .toList();
            final initial =
                double.tryParse(value) ??
                (recent.isNotEmpty ? recent.first : 70.0);
            final picked = await showDialog<String>(
              context: context,
              builder: (_) => WeightDialog(
                habitName: habit.name,
                initialValue: initial,
                recentValues: recent,
              ),
            );
            if (picked == null) return;
            await repo.setHabitValue(
              date: todayStr,
              habitId: habit.id,
              value: picked,
            );
          } else {
            await repo.setHabitValue(
              date: todayStr,
              habitId: habit.id,
              value: value == 'x' ? '' : 'x',
            );
          }
          try {
            await bg.triggerImmediateSync();
          } on Exception {
            // Ignored in tests.
          }
        },
      ),
    );
  }

  Future<void> _editShortLabel(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(text: mark);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Short mark for ${habit.name}'),
        content: TextField(
          controller: ctrl,
          maxLength: 3,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '1–3 characters (leave blank for default)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null) return;
    final db = ref.read(databaseProvider);
    final settings = ref.read(settingsStoreProvider);
    final clock = ref.read(clockProvider);
    await db.setHabitShortLabel(habit.id, result.isEmpty ? null : result);
    try {
      await WidgetBridge.pushSnapshot(db: db, settings: settings, now: clock);
    } on Object {
      // Ignored in tests.
    }
  }
}

class _SevenDayGrid extends StatelessWidget {
  const _SevenDayGrid({
    required this.habits,
    required this.days,
    required this.lookup,
  });

  final List<Habit> habits;
  final List<DateTime> days;
  final Map<(String, String), String> lookup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 84),
                for (final d in days)
                  Expanded(
                    child: Center(
                      child: Text(
                        DateFormat('E').format(d).substring(0, 1),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (final h in habits)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 84,
                      child: Text(
                        h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    for (final d in days)
                      Expanded(
                        child: Center(
                          child: _cell(
                            context,
                            lookup[(formatIsoDate(d), h.id)] ?? '',
                            h.kind,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, String val, String kind) {
    final scheme = Theme.of(context).colorScheme;
    if (kind == 'number') {
      return Text(
        val.isEmpty ? '·' : val.split('.').first,
        style: Theme.of(context).textTheme.labelSmall,
      );
    }
    if (val == 'x') {
      return Icon(Icons.check_circle, size: 16, color: scheme.primary);
    }
    if (val == '-') {
      return Text('–', style: TextStyle(color: scheme.onSurfaceVariant));
    }
    return Icon(
      Icons.radio_button_unchecked,
      size: 16,
      color: scheme.outlineVariant,
    );
  }
}

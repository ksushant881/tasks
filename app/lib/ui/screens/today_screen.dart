import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/reminder_tile.dart';
import '../widgets/snackbar_helper.dart';
import '../widgets/weight_dialog.dart';
import 'edit_screen.dart';

/// Today start screen showing Overdue, Today, and today's habit chips.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final todayStr = formatIsoDate(now);
    final remindersAsync = ref.watch(groupedRemindersProvider);
    final habitsAsync = ref.watch(activeHabitsProvider);
    final entriesAsync = ref.watch(habitEntriesProvider);

    return remindersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load reminders: $err'),
        ),
      ),
      data: (grouped) {
        final habits = habitsAsync.valueOrNull ?? const <Habit>[];
        final entries = entriesAsync.valueOrNull ?? const <HabitEntry>[];
        final entryByHabit = {
          for (final e in entries)
            if (e.date == todayStr) e.habitId: e.value,
        };

        final hasReminders =
            grouped.overdue.isNotEmpty ||
            grouped.today.isNotEmpty ||
            grouped.noDate.isNotEmpty;
        final leftCount =
            grouped.overdue.length +
            grouped.today.length +
            grouped.noDate.length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
          children: [
            Text(
              DateFormat('EEEE, d MMM').format(now),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (leftCount > 0) ...[
              const SizedBox(height: 4),
              Text(
                formatLeftSummary(
                  leftCount: leftCount,
                  overdueCount: grouped.overdue.length,
                ),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (!hasReminders)
              _EmptyTodayState()
            else ...[
              if (grouped.overdue.isNotEmpty) ...[
                _SectionHeader(
                  title: 'Overdue',
                  color: Theme.of(context).colorScheme.error,
                ),
                for (final r in grouped.overdue)
                  _buildTile(context, ref, r, todayStr),
                const SizedBox(height: 12),
              ],
              if (grouped.today.isNotEmpty) ...[
                const _SectionHeader(title: 'Today'),
                for (final r in grouped.today)
                  _buildTile(context, ref, r, todayStr),
                const SizedBox(height: 12),
              ],
              if (grouped.noDate.isNotEmpty) ...[
                const _SectionHeader(title: 'No date'),
                for (final r in grouped.noDate)
                  _buildTile(context, ref, r, todayStr),
              ],
            ],
            if (habits.isNotEmpty) ...[
              const SizedBox(height: 16),
              const _SectionHeader(title: 'Habits today'),
              const SizedBox(height: 4),
              _TodayHabitStrip(
                todayStr: todayStr,
                weekdayCode: _weekdayCode(now.weekday),
                habits: habits,
                entryByHabit: entryByHabit,
                allEntries: entries,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildTile(
    BuildContext context,
    WidgetRef ref,
    Reminder r,
    String todayStr,
  ) {
    return ReminderTile(
      reminder: r,
      todayStr: todayStr,
      onToggleComplete: () async {
        final repo = ref.read(repositoryProvider);
        final bg = ref.read(backgroundSyncProvider);
        final messengerContext = context;
        await repo.toggleComplete(r);
        try {
          await bg.triggerImmediateSync();
        } on Exception {
          // Ignored in tests.
        }
        if (!messengerContext.mounted) return;
        showAppSnackBar(
          messengerContext,
          'Completed "${r.title}"',
          actionLabel: 'Undo',
          onAction: () async {
            await repo.toggleComplete(r.copyWith(completedAt: 1));
          },
        );
      },
      onTap: () async {
        final repo = ref.read(repositoryProvider);
        final result = await Navigator.of(context).push<String>(
          MaterialPageRoute(builder: (_) => EditReminderScreen(reminder: r)),
        );
        if (result == 'deleted' && context.mounted) {
          showAppSnackBar(
            context,
            'Deleted "${r.title}"',
            actionLabel: 'Undo',
            onAction: () async {
              await repo.restore(r);
            },
          );
        }
      },
    );
  }

  String _weekdayCode(int weekday) {
    const codes = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return codes[weekday - 1];
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.color});

  final String title;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: color ?? Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class _EmptyTodayState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(Icons.check_circle_outline, size: 40, color: scheme.primary),
          const SizedBox(height: 8),
          Text(
            'Nothing due today',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _TodayHabitStrip extends ConsumerWidget {
  const _TodayHabitStrip({
    required this.todayStr,
    required this.weekdayCode,
    required this.habits,
    required this.entryByHabit,
    required this.allEntries,
  });

  final String todayStr;
  final String weekdayCode;
  final List<Habit> habits;
  final Map<String, String> entryByHabit;
  final List<HabitEntry> allEntries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [for (final h in habits) _buildChip(context, ref, h, scheme)],
    );
  }

  Widget _buildChip(
    BuildContext context,
    WidgetRef ref,
    Habit h,
    ColorScheme scheme,
  ) {
    final val = entryByHabit[h.id] ?? '';
    final isSkipped = h.skipWeekdays.contains(weekdayCode);
    final isDone = h.kind == 'number' ? val.isNotEmpty : val == 'x';

    final label = h.kind == 'number' && val.isNotEmpty
        ? '${h.name}: $val'
        : (isSkipped && !isDone ? '${h.name} (–)' : h.name);

    return FilterChip(
      selected: isDone,
      label: Text(label),
      onSelected: (_) async {
        final repo = ref.read(repositoryProvider);
        final bg = ref.read(backgroundSyncProvider);
        if (h.kind == 'number') {
          final recent = allEntries
              .where((e) => e.habitId == h.id)
              .map((e) => double.tryParse(e.value))
              .whereType<double>()
              .take(7)
              .toList();
          final initial =
              double.tryParse(val) ?? (recent.isNotEmpty ? recent.first : 70.0);
          final picked = await showDialog<String>(
            context: context,
            builder: (_) => WeightDialog(
              habitName: h.name,
              initialValue: initial,
              recentValues: recent,
            ),
          );
          if (picked == null) return;
          await repo.setHabitValue(
            date: todayStr,
            habitId: h.id,
            value: picked,
          );
        } else {
          final next = val == 'x' ? '' : 'x';
          await repo.setHabitValue(date: todayStr, habitId: h.id, value: next);
        }
        try {
          await bg.triggerImmediateSync();
        } on Exception {
          // Ignored in tests.
        }
      },
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/widget/widget_bridge.dart';
import '../../domain/habits/habit_progress.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../theme/app_theme.dart';
import '../widgets/habit_widgets.dart';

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
        final weekdayCode = _weekdayCodes[now.weekday - 1];
        final valueByHabit = {
          for (final h in habits) h.id: lookup[(todayStr, h.id)] ?? '',
        };
        final progress = countHabitProgress(
          habits: habits,
          valueByHabit: valueByHabit,
          weekdayCode: weekdayCode,
        );
        final streaks = {
          for (final st in computeHabitStats(
            habits: habits,
            entries: entries,
            now: now,
          ))
            st.habit.id: st.currentStreak,
        };
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
          children: [
            _ProgressHeader(done: progress.done, total: progress.total),
            const SizedBox(height: 20),
            const SectionTitle(title: "Today's habits", icon: Icons.today),
            for (final h in habits)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _TodayHabitCard(
                  habit: h,
                  mark: marks[h.id] ?? h.effectiveShortLabel,
                  todayStr: todayStr,
                  skippedToday: h.skipWeekdays.contains(weekdayCode),
                  value: valueByHabit[h.id] ?? '',
                  streak: streaks[h.id],
                  week: [
                    for (final d in days)
                      lookup[(formatIsoDate(d), h.id)] ?? '',
                  ],
                  allEntries: entries,
                ),
              ),
            const SizedBox(height: 10),
            const SectionTitle(
              title: 'Last 7 days',
              icon: Icons.calendar_view_week,
            ),
            _SevenDayGrid(
              habits: habits,
              days: days,
              lookup: lookup,
              allEntries: entries,
            ),
          ],
        );
      },
    );
  }
}

const _weekdayCodes = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ratio = total == 0 ? 0.0 : done / total;
    final title = total == 0
        ? 'Rest day'
        : done == total
        ? 'All done today'
        : '$done of $total done today';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            ProgressRing(
              progress: ratio,
              color: scheme.primary,
              trackColor: scheme.surfaceContainerHighest,
              size: 56,
              strokeWidth: 6,
              child: Text(
                '${(ratio * 100).round()}%',
                style: text.labelMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    done == total && total > 0
                        ? 'Nice work. See you tomorrow.'
                        : 'Tap a circle to tick it off.',
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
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
}

class _TodayHabitCard extends ConsumerWidget {
  const _TodayHabitCard({
    required this.habit,
    required this.mark,
    required this.todayStr,
    required this.skippedToday,
    required this.value,
    required this.streak,
    required this.week,
    required this.allEntries,
  });

  final Habit habit;
  final String mark;
  final String todayStr;
  final bool skippedToday;
  final String value;
  final int? streak;

  /// Values for the last 7 days, oldest first.
  final List<String> week;
  final List<HabitEntry> allEntries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDone = isHabitValueDone(habit.kind, value);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isNumber = habit.kind == 'number';
    final number = double.tryParse(value);

    void onTap() => toggleOrLogHabit(
      context: context,
      ref: ref,
      habit: habit,
      date: todayStr,
      value: value,
      allEntries: allEntries,
    );

    final Widget subtitle;
    if (isNumber) {
      subtitle = Text(
        value.isNotEmpty ? '$value kg' : 'Tap to log',
        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      );
    } else {
      final s = streak ?? 0;
      subtitle = Row(
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: 16,
            color: s > 0 ? scheme.tertiary : scheme.outline,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              s > 0
                  ? '$s-day streak'
                  : (skippedToday && !isDone ? 'Rest day' : 'No streak yet'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodyMedium?.copyWith(
                color: s > 0 ? scheme.tertiary : scheme.onSurfaceVariant,
                fontWeight: s > 0 ? FontWeight.w600 : null,
              ),
            ),
          ),
        ],
      );
    }

    return Card(
      child: InkWell(
        onTap: onTap,
        onLongPress: () => _editShortLabel(context, ref),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              HabitTickButton(
                mark: isNumber ? 'kg' : mark,
                done: isDone,
                skipped: skippedToday && !isDone,
                valueText: isNumber && number != null
                    ? number.toStringAsFixed(1)
                    : null,
                size: 48,
                semanticLabel: isNumber
                    ? 'Log ${habit.name}'
                    : (isDone ? 'Untick ${habit.name}' : 'Tick ${habit.name}'),
                onTap: onTap,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    subtitle,
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isNumber)
                Icon(Icons.edit_outlined, color: scheme.onSurfaceVariant)
              else
                _WeekDots(values: week),
            ],
          ),
        ),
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

class _WeekDots extends StatelessWidget {
  const _WeekDots({required this.values});

  final List<String> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in values)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: v == 'x'
                    ? scheme.primary
                    : v == '-'
                    ? scheme.outlineVariant
                    : scheme.surfaceContainerHighest,
              ),
            ),
        ],
      ),
    );
  }
}

/// Last 7 days; tapping a cell ticks, unticks or logs that habit for that day.
class _SevenDayGrid extends ConsumerWidget {
  const _SevenDayGrid({
    required this.habits,
    required this.days,
    required this.lookup,
    required this.allEntries,
  });

  final List<Habit> habits;
  final List<DateTime> days;
  final Map<(String, String), String> lookup;
  final List<HabitEntry> allEntries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 88),
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        DateFormat('E').format(days[i]).substring(0, 1),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: i == days.length - 1
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: i == days.length - 1
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final h in habits)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 88,
                      child: Text(
                        h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    for (final d in days)
                      Expanded(
                        child: _tapCell(
                          context,
                          ref,
                          h,
                          formatIsoDate(d),
                          lookup[(formatIsoDate(d), h.id)] ?? '',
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

  Widget _tapCell(
    BuildContext context,
    WidgetRef ref,
    Habit habit,
    String date,
    String val,
  ) {
    final done = val == 'x';
    return Semantics(
      button: true,
      label: habit.kind == 'number'
          ? 'Log ${habit.name} on $date'
          : '${done ? 'Untick' : 'Tick'} ${habit.name} on $date',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.control),
        onTap: () => toggleOrLogHabit(
          context: context,
          ref: ref,
          habit: habit,
          date: date,
          value: val,
          allEntries: allEntries,
        ),
        child: SizedBox(
          height: 36,
          child: Center(child: _cell(context, val, habit.kind)),
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, String val, String kind) {
    final scheme = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelSmall;
    if (kind == 'number') {
      return SizedBox(
        height: 24,
        child: Center(
          child: Text(
            val.isEmpty ? '·' : val.split('.').first,
            style: label?.copyWith(
              fontWeight: val.isEmpty ? null : FontWeight.w700,
              color: val.isEmpty ? scheme.outline : scheme.onSurface,
            ),
          ),
        ),
      );
    }
    final Color fill;
    Widget? child;
    if (val == 'x') {
      fill = scheme.primary;
      child = Icon(Icons.check_rounded, size: 14, color: scheme.onPrimary);
    } else if (val == '-') {
      fill = scheme.surfaceContainerHigh;
      child = Text('–', style: label?.copyWith(color: scheme.onSurfaceVariant));
    } else {
      fill = scheme.surfaceContainerHighest.withValues(alpha: 0.6);
    }
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Center(child: child),
    );
  }
}

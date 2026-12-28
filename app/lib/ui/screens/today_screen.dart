import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/claude/claude_usage.dart';
import '../../domain/habits/habit_progress.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../theme/app_theme.dart';
import '../widgets/habit_widgets.dart';
import '../widgets/reminder_tile.dart';
import '../widgets/snackbar_helper.dart';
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
    final claude = ref.watch(claudeUsageProvider).valueOrNull;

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

        final weekdayCode = _weekdayCode(now.weekday);
        final progress = countHabitProgress(
          habits: habits,
          valueByHabit: entryByHabit,
          weekdayCode: weekdayCode,
        );

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
          children: [
            _TodaySummaryCard(
              now: now,
              reminderSummary: leftCount > 0
                  ? formatLeftSummary(
                      leftCount: leftCount,
                      overdueCount: grouped.overdue.length,
                    )
                  : 'Nothing due',
              habitsDone: progress.done,
              habitsTotal: progress.total,
            ),
            const SizedBox(height: 20),
            if (!hasReminders)
              _EmptyTodayState()
            else ...[
              if (grouped.overdue.isNotEmpty)
                _ReminderGroup(
                  title: 'Overdue',
                  icon: Icons.error_outline,
                  color: Theme.of(context).colorScheme.error,
                  children: [
                    for (final r in grouped.overdue)
                      _buildTile(context, ref, r, todayStr),
                  ],
                ),
              if (grouped.today.isNotEmpty)
                _ReminderGroup(
                  title: 'Today',
                  icon: Icons.wb_sunny_outlined,
                  children: [
                    for (final r in grouped.today)
                      _buildTile(context, ref, r, todayStr),
                  ],
                ),
              if (grouped.noDate.isNotEmpty)
                _ReminderGroup(
                  title: 'No date',
                  icon: Icons.inbox_outlined,
                  children: [
                    for (final r in grouped.noDate)
                      _buildTile(context, ref, r, todayStr),
                  ],
                ),
            ],
            if (habits.isNotEmpty) ...[
              const SizedBox(height: 4),
              SectionTitle(
                title: 'Habits today',
                icon: Icons.track_changes,
                count: progress.total - progress.done,
              ),
              _TodayHabitStrip(
                todayStr: todayStr,
                weekdayCode: weekdayCode,
                habits: habits,
                entryByHabit: entryByHabit,
                allEntries: entries,
              ),
            ],
            if (claude != null) ...[
              const SizedBox(height: 16),
              const SectionTitle(title: 'Claude limits', icon: Icons.speed),
              _ClaudeCard(usage: claude, now: now),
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

class _TodaySummaryCard extends StatelessWidget {
  const _TodaySummaryCard({
    required this.now,
    required this.reminderSummary,
    required this.habitsDone,
    required this.habitsTotal,
  });

  final DateTime now;
  final String reminderSummary;
  final int habitsDone;
  final int habitsTotal;

  static const _amber = Color(0xFFF4BE55);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isLight = scheme.brightness == Brightness.light;
    final base = isLight ? scheme.primary : scheme.primaryContainer;
    final fg = isLight ? scheme.onPrimary : scheme.onPrimaryContainer;
    final allDone = habitsTotal > 0 && habitsDone == habitsTotal;

    final habitLine = habitsTotal == 0
        ? 'No habits today'
        : allDone
        ? 'All habits done'
        : '$habitsDone of $habitsTotal habits done';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl - 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.hero),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, Color.lerp(base, Colors.black, 0.28)!],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('EEEE').format(now).toUpperCase(),
                  style: text.labelMedium?.copyWith(
                    color: fg.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat('d MMMM').format(now),
                  style: text.headlineMedium?.copyWith(color: fg),
                ),
                const SizedBox(height: 12),
                _SummaryLine(
                  icon: Icons.notifications_none_rounded,
                  text: reminderSummary,
                  color: fg,
                ),
                const SizedBox(height: 4),
                _SummaryLine(
                  icon: allDone
                      ? Icons.local_fire_department_rounded
                      : Icons.track_changes,
                  text: habitLine,
                  color: fg,
                ),
              ],
            ),
          ),
          if (habitsTotal > 0) ...[
            const SizedBox(width: 12),
            ProgressRing(
              progress: habitsDone / habitsTotal,
              color: _amber,
              trackColor: fg.withValues(alpha: 0.18),
              size: 76,
              strokeWidth: 8,
              child: Text(
                '$habitsDone/$habitsTotal',
                style: text.titleMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color.withValues(alpha: 0.85)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: color.withValues(alpha: 0.92)),
          ),
        ),
      ],
    );
  }
}

class _ReminderGroup extends StatelessWidget {
  const _ReminderGroup({
    required this.title,
    required this.icon,
    required this.children,
    this.color,
  });

  final String title;
  final IconData icon;
  final Color? color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: title,
            icon: icon,
            color: color,
            count: children.length,
          ),
          ReminderCard(children: children),
        ],
      ),
    );
  }
}

class _ClaudeCard extends StatelessWidget {
  const _ClaudeCard({required this.usage, required this.now});

  final ClaudeUsage usage;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (name, limit) in [
              ('5 hours', usage.session),
              ('Week', usage.week),
            ]) ...[
              Text('$name: ${limit.leftAt(now)}% left', style: text.titleSmall),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: _LimitBar(
                  left: limit.leftAt(now) / 100,
                  timeLeft: limit.isResetBy(now) ? 1 : limit.timeLeftAt(now),
                  color: switch (usage.pace(limit, now)) {
                    ClaudePace.slow => scheme.tertiary,
                    ClaudePace.fast => scheme.error,
                    _ => scheme.primary,
                  },
                ),
              ),
              const SizedBox(height: 4),
              if (usage.paceText(limit, now) case final pace?)
                Text(pace, style: text.bodyMedium),
              Text(ClaudeUsage.resetText(limit, now), style: muted),
              const SizedBox(height: 14),
            ],
            Text('Line on the bar: time left', style: muted),
            Text(usage.footer(now), style: muted),
          ],
        ),
      ),
    );
  }
}

/// What is left of a limit, with a line where the time left is: a bar that
/// reaches past the line means the limit is used too slowly.
class _LimitBar extends StatelessWidget {
  const _LimitBar({
    required this.left,
    required this.timeLeft,
    required this.color,
  });

  final double left;
  final double timeLeft;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      child: Stack(
        alignment: Alignment.center,
        children: [
          LinearProgressIndicator(
            value: left,
            minHeight: 8,
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          Align(
            alignment: Alignment(timeLeft * 2 - 1, 0),
            child: Container(
              width: 3,
              height: 16,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTodayState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 32,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nothing due today',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                'Enjoy the free time.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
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
    final marks = assignShortLabels(habits);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Even columns of at least 72 dp so wrapped rows line up.
            final columns = (constraints.maxWidth / 72).floor().clamp(1, 99);
            final itemWidth = constraints.maxWidth / columns;
            return Wrap(
              runSpacing: 12,
              children: [
                for (final h in habits)
                  SizedBox(
                    width: itemWidth,
                    child: Column(
                      children: [
                        _buildButton(
                          context,
                          ref,
                          h,
                          marks[h.id] ?? h.effectiveShortLabel,
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Text(
                            h.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: text.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildButton(
    BuildContext context,
    WidgetRef ref,
    Habit h,
    String mark,
  ) {
    final val = entryByHabit[h.id] ?? '';
    final isDone = isHabitValueDone(h.kind, val);
    final isSkipped = h.skipWeekdays.contains(weekdayCode);
    final number = double.tryParse(val);
    return HabitTickButton(
      mark: h.kind == 'number' ? 'kg' : mark,
      done: isDone,
      skipped: isSkipped && !isDone,
      valueText: h.kind == 'number' && number != null
          ? number.toStringAsFixed(1)
          : null,
      semanticLabel: h.kind == 'number'
          ? (isDone ? '${h.name}: $val' : 'Log ${h.name}')
          : (isDone ? 'Untick ${h.name}' : 'Tick ${h.name}'),
      onTap: () => toggleOrLogHabit(
        context: context,
        ref: ref,
        habit: h,
        date: todayStr,
        value: val,
        allEntries: allEntries,
      ),
    );
  }
}

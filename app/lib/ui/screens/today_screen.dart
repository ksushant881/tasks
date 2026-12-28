import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/claude/claude_usage.dart';
import '../../domain/habits/habit_progress.dart';
import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/habit_widgets.dart';
import '../widgets/reminder_tile.dart';
import '../widgets/snackbar_helper.dart';
import 'edit_screen.dart';

/// Today start screen, kept to about one phone screen: the first reminders,
/// the habits still open and the Claude limits; the rest opens on a tap.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  static const _shownReminders = 5;

  bool _allReminders = false;
  bool _allHabits = false;

  @override
  Widget build(BuildContext context) {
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

        final reminders = [
          ...grouped.overdue,
          ...grouped.today,
          ...grouped.noDate,
        ];
        // One more row takes no more room than the button would.
        final cut = !_allReminders && reminders.length > _shownReminders + 1;
        final shown = cut ? reminders.take(_shownReminders) : reminders;

        final weekdayCode = _weekdayCode(now.weekday);
        final progress = countHabitProgress(
          habits: habits,
          valueByHabit: entryByHabit,
          weekdayCode: weekdayCode,
        );

        final openHabits = [
          for (final h in habits)
            if (!h.skipWeekdays.contains(weekdayCode) &&
                !isHabitValueDone(h.kind, entryByHabit[h.id] ?? ''))
              h,
        ];
        final shownHabits = _allHabits ? habits : openHabits;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
          children: [
            _TodayHeader(
              now: now,
              summary: reminders.isEmpty
                  ? 'Nothing due'
                  : formatLeftSummary(
                      leftCount: reminders.length,
                      overdueCount: grouped.overdue.length,
                    ),
            ),
            if (reminders.isNotEmpty)
              ReminderCard(
                children: [
                  for (final r in shown) _buildTile(context, ref, r, todayStr),
                  if (cut)
                    TextButton(
                      onPressed: () => setState(() => _allReminders = true),
                      child: Text(
                        'Show ${reminders.length - _shownReminders} more',
                      ),
                    ),
                ],
              ),
            if (habits.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${progress.done} of ${progress.total} habits done',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (_allHabits || openHabits.length < habits.length)
                    TextButton(
                      onPressed: () => setState(() => _allHabits = !_allHabits),
                      child: Text(_allHabits ? 'Show open' : 'Show all'),
                    )
                  else
                    const SizedBox(height: 48),
                ],
              ),
              if (shownHabits.isNotEmpty)
                _TodayHabitStrip(
                  todayStr: todayStr,
                  weekdayCode: weekdayCode,
                  habits: shownHabits,
                  marks: assignShortLabels(habits),
                  entryByHabit: entryByHabit,
                  allEntries: entries,
                ),
            ],
            if (claude != null) ...[
              const SizedBox(height: 16),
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

class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.now, required this.summary});

  final DateTime now;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(DateFormat('EEEE, d MMMM').format(now), style: text.bodyMedium),
          Text(
            summary,
            style: text.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Both Claude limits side by side; a tap opens the resets and the advice.
class _ClaudeCard extends StatefulWidget {
  const _ClaudeCard({required this.usage, required this.now});

  final ClaudeUsage usage;
  final DateTime now;

  @override
  State<_ClaudeCard> createState() => _ClaudeCardState();
}

class _ClaudeCardState extends State<_ClaudeCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final usage = widget.usage;
    final now = widget.now;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final limits = [('5 hours', usage.session), ('Week', usage.week)];
    return Card(
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Claude limits', style: text.titleSmall),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                    semanticLabel: _open ? 'Show less' : 'Show more',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, (name, limit)) in limits.indexed) ...[
                    if (i > 0) const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$name: ${limit.leftAt(now)}% left'),
                          const SizedBox(height: 4),
                          ExcludeSemantics(
                            child: _LimitBar(
                              left: limit.leftAt(now) / 100,
                              timeLeft: limit.isResetBy(now)
                                  ? 1
                                  : limit.timeLeftAt(now),
                              color: switch (usage.pace(limit, now)) {
                                ClaudePace.slow => scheme.tertiary,
                                ClaudePace.fast => scheme.error,
                                _ => scheme.primary,
                              },
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(usage.shortPace(limit, now), style: muted),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (_open) ...[
                for (final (name, limit) in limits) ...[
                  const SizedBox(height: 12),
                  if (usage.paceText(limit, now) case final pace?)
                    Text('$name: $pace', style: text.bodyMedium),
                  Text(
                    '$name ${ClaudeUsage.resetText(limit, now)}',
                    style: muted,
                  ),
                ],
                const SizedBox(height: 12),
                Text('Line on the bar: time left', style: muted),
                Text(usage.footer(now), style: muted),
              ],
            ],
          ),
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

class _TodayHabitStrip extends ConsumerWidget {
  const _TodayHabitStrip({
    required this.todayStr,
    required this.weekdayCode,
    required this.habits,
    required this.marks,
    required this.entryByHabit,
    required this.allEntries,
  });

  final String todayStr;
  final String weekdayCode;
  final List<Habit> habits;
  final Map<String, String> marks;
  final Map<String, String> entryByHabit;
  final List<HabitEntry> allEntries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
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

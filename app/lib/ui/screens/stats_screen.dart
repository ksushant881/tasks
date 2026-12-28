import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/claude/claude_usage.dart';
import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/habit_widgets.dart';
import 'year_in_review_screen.dart';

/// Personal statistics screen for habits, weight, and reminders.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  int _weightRangeDays = 30;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final habitsAsync = ref.watch(activeHabitsProvider);
    final entriesAsync = ref.watch(habitEntriesProvider);
    final remindersAsync = ref.watch(liveRemindersProvider);
    final claude = ref.watch(claudeUsageProvider).valueOrNull;

    final habits = habitsAsync.valueOrNull ?? const <Habit>[];
    final entries = entriesAsync.valueOrNull ?? const <HabitEntry>[];
    final reminders = remindersAsync.valueOrNull ?? const <Reminder>[];

    final habitStats = computeHabitStats(
      habits: habits,
      entries: entries,
      now: now,
    );
    final claudeWeeks = ClaudeWeeks.from(entries, claude, now);
    final weightHabit = habits.where((h) => h.kind == 'number').firstOrNull;
    final weightStats = weightHabit == null
        ? null
        : computeWeightStats(
            habitId: weightHabit.id,
            entries: entries,
            rangeDays: _weightRangeDays,
            now: now,
          );
    final reminderStats = computeReminderStats(reminders: reminders, now: now);
    final reviewYear = defaultReviewYear(now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (claude != null || claudeWeeks.finished.isNotEmpty) ...[
          const SectionTitle(title: 'Claude weekly limit'),
          _ClaudeWeeksCard(usage: claude, weeks: claudeWeeks, now: now),
          const SizedBox(height: 24),
        ],
        const SectionTitle(title: 'Habits, last 30 days'),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: habitStats.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No check habits yet.'),
                  )
                : Column(
                    children: [
                      for (final hs in habitStats)
                        _HabitRow(key: ValueKey(hs.habit.id), stats: hs),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle(title: 'Weight'),
        _WeightSection(
          stats: weightStats,
          rangeDays: _weightRangeDays,
          onRangeChanged: (days) => setState(() => _weightRangeDays = days),
        ),
        const SizedBox(height: 24),
        const SectionTitle(title: 'Reminders'),
        _ReminderSection(stats: reminderStats),
        const SizedBox(height: 24),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            title: Text('Year $reviewYear'),
            subtitle: const Text('Year in review'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => YearInReviewScreen(year: reviewYear),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A name, a bar and a percentage on one line.
class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.percent,
    this.color,
    this.trailing,
  });

  final String label;

  /// Null when there is nothing to count yet.
  final int? percent;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    return Row(
      children: [
        SizedBox(
          width: scaler.scale(96),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ExcludeSemantics(
            child: LinearProgressIndicator(
              value: (percent ?? 0) / 100,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              color: color ?? scheme.primary,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ),
        SizedBox(
          width: scaler.scale(52),
          child: Text(
            percent == null ? '–' : '$percent%',
            textAlign: TextAlign.end,
            style: text.titleSmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A big number with what it means below.
class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: text.headlineSmall),
          Text(
            label,
            style: text.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// How much of the weekly Claude limit gets used, week by week.
class _ClaudeWeeksCard extends StatelessWidget {
  const _ClaudeWeeksCard({
    required this.usage,
    required this.weeks,
    required this.now,
  });

  final ClaudeUsage? usage;
  final ClaudeWeeks weeks;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final average = weeks.averageUsed;
    final count = weeks.finished.length;
    final week = usage?.week;
    final running = week != null && !week.isResetBy(now) ? week : null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (average != null)
              _Figure(
                value: '$average% used',
                label: count == 1
                    ? 'Last week. ${100 - average}% went unused'
                    : 'Average of the last $count weeks. '
                          '${100 - average}% went unused',
              )
            else
              _Figure(
                value: '${running?.used ?? 0}% used so far',
                label: 'The first result comes when this week ends',
              ),
            const SizedBox(height: 16),
            if (running != null) ...[
              _BarRow(
                label: 'This week',
                percent: running.used.clamp(0, 100),
                color: scheme.tertiary,
              ),
              const SizedBox(height: 4),
              Text(
                usage!.paceText(running, now) ??
                    'Week ${ClaudeUsage.resetText(running, now)}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            for (final w in weeks.finished) ...[
              const SizedBox(height: 12),
              _BarRow(
                label: 'To ${DateFormat('d MMM').format(w.resetDay)}',
                percent: w.used,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One habit on one line; a tap opens its streaks and this month's calendar.
class _HabitRow extends StatefulWidget {
  const _HabitRow({required this.stats, super.key});

  final HabitStats stats;

  @override
  State<_HabitRow> createState() => _HabitRowState();
}

class _HabitRowState extends State<_HabitRow> {
  bool _open = false;

  static const _weekdays = {
    'MON': 'Mondays',
    'TUE': 'Tuesdays',
    'WED': 'Wednesdays',
    'THU': 'Thursdays',
    'FRI': 'Fridays',
    'SAT': 'Saturdays',
    'SUN': 'Sundays',
  };

  @override
  Widget build(BuildContext context) {
    final stats = widget.stats;
    final scheme = Theme.of(context).colorScheme;
    int? pct(double? v) => v == null ? null : (v * 100).round();
    final missed = _weekdays[stats.mostMissedWeekday];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _BarRow(
              label: stats.habit.name,
              percent: pct(stats.last30Pct),
              trailing: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  _open ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                  semanticLabel: _open ? 'Show less' : 'Show more',
                ),
              ),
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (value, label) in [
                      (_days(stats.currentStreak), 'Streak now'),
                      (_days(stats.bestStreak), 'Best streak'),
                      (
                        stats.weekPct == null ? '–' : '${pct(stats.weekPct)}%',
                        'This week',
                      ),
                    ])
                      Expanded(
                        child: _Figure(value: value, label: label),
                      ),
                  ],
                ),
                if (missed != null) ...[
                  const SizedBox(height: 12),
                  Text('Missed most often on $missed'),
                ],
                const SizedBox(height: 16),
                _MonthCalendar(cells: stats.heatmap),
                const SizedBox(height: 12),
                const _CalendarLegend(),
              ],
            ),
          ),
      ],
    );
  }
}

String _days(num n) =>
    '${n == n.roundToDouble() ? n.round() : n} ${n == 1 ? 'day' : 'days'}';

/// Weight line chart on a date axis: a missing day breaks the daily line
/// instead of being drawn over.
class _WeightChart extends StatelessWidget {
  const _WeightChart({required this.points});

  final List<WeightPoint> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final start = DateTime(
      points.first.date.year,
      points.first.date.month,
      points.first.date.day,
    );
    double x(DateTime d) =>
        DateTime(d.year, d.month, d.day).difference(start).inDays.toDouble();

    final daily = <FlSpot>[];
    final average = <FlSpot>[];
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (i > 0 && x(p.date) - x(points[i - 1].date) > 1) {
        daily.add(FlSpot.nullSpot);
      }
      daily.add(FlSpot(x(p.date), p.value));
      average.add(FlSpot(x(p.date), p.movingAvg7d));
    }

    final values = [
      for (final p in points) ...[p.value, p.movingAvg7d],
    ];
    var minY = values.reduce((a, b) => a < b ? a : b);
    var maxY = values.reduce((a, b) => a > b ? a : b);
    if (maxY - minY < 1) {
      final mid = (maxY + minY) / 2;
      minY = mid - 0.5;
      maxY = mid + 0.5;
    }
    final yInterval = ((maxY - minY) / 3 * 10).ceilToDouble() / 10;
    final maxX = x(points.last.date);
    final xInterval = maxX <= 0 ? 1.0 : (maxX / 3).ceilToDouble();

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minY: minY,
          maxY: maxY,
          minX: 0,
          maxX: maxX <= 0 ? 1 : maxX,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: yInterval,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(v.toStringAsFixed(1), style: labelStyle),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: xInterval,
                getTitlesWidget: (v, meta) {
                  final d = start.add(Duration(days: v.round()));
                  return SideTitleWidget(
                    meta: meta,
                    child: Text('${d.day}/${d.month}', style: labelStyle),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: daily,
              color: scheme.primary,
              dotData: const FlDotData(show: true),
            ),
            LineChartBarData(
              spots: average,
              color: scheme.tertiary,
              dotData: const FlDotData(show: false),
              isCurved: true,
              preventCurveOverShooting: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

Color _heatColor(ColorScheme scheme, String state) {
  switch (state) {
    case 'done':
      return scheme.primary;
    case 'skip':
      return scheme.surfaceContainerHighest;
    case 'missed':
      return scheme.errorContainer;
    default:
      return scheme.surfaceContainerLow;
  }
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final (state, label) in const [
          ('done', 'Done'),
          ('missed', 'Missed'),
          ('skip', 'Day off'),
        ])
          _LegendDot(color: _heatColor(scheme, state), label: label),
      ],
    );
  }
}

/// This month as a calendar, Monday first; days without data have no colour.
class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({required this.cells});

  final List<HeatmapCell> cells;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelMedium;
    final byPlace = {for (final c in cells) (c.weekIndex, c.weekday): c};
    final weeks = cells.isEmpty ? 0 : cells.last.weekIndex + 1;

    Widget day(HeatmapCell c) {
      final (background, foreground) = switch (c.state) {
        'done' => (_heatColor(scheme, c.state), scheme.onPrimary),
        'missed' => (_heatColor(scheme, c.state), scheme.onErrorContainer),
        'skip' => (_heatColor(scheme, c.state), scheme.onSurfaceVariant),
        _ => (Colors.transparent, scheme.onSurfaceVariant),
      };
      return Container(
        height: 32,
        margin: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '${c.date.day}',
          semanticsLabel: switch (c.state) {
            'done' || 'missed' => '${c.date.day} ${c.state}',
            'skip' => '${c.date.day} day off',
            _ => null,
          },
          style: label?.copyWith(color: foreground),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    d,
                    textAlign: TextAlign.center,
                    style: label?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var w = 0; w < weeks; w++)
          Row(
            children: [
              for (var wd = 1; wd <= 7; wd++)
                Expanded(
                  child: switch (byPlace[(w, wd)]) {
                    final c? => day(c),
                    null => const SizedBox.shrink(),
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _WeightSection extends StatelessWidget {
  const _WeightSection({
    required this.stats,
    required this.rangeDays,
    required this.onRangeChanged,
  });

  final WeightStats? stats;
  final int rangeDays;
  final ValueChanged<int> onRangeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pts = stats?.points ?? const <WeightPoint>[];

    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final changes = [
      for (final (change, days) in [
        (stats?.change7d, 7),
        (stats?.change30d, 30),
      ])
        if (change != null)
          '${change < 0 ? '−' : '+'}${change.abs().toStringAsFixed(2)} kg '
              'in $days days',
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pts.isEmpty)
              Text('No weight entries in the last $rangeDays days')
            else ...[
              _Figure(
                value: '${pts.last.value.toStringAsFixed(2)} kg',
                label: changes.isEmpty ? 'Latest' : changes.join(' · '),
              ),
              const SizedBox(height: 4),
              Text(
                'Lowest ${stats!.minValue!.toStringAsFixed(2)} kg · '
                'highest ${stats!.maxValue!.toStringAsFixed(2)} kg',
                style: muted,
              ),
            ],
            const SizedBox(height: 16),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 30, label: Text('30 days')),
                ButtonSegment(value: 90, label: Text('90 days')),
                ButtonSegment(value: 365, label: Text('1 year')),
              ],
              selected: {rangeDays},
              onSelectionChanged: (s) => onRangeChanged(s.first),
            ),
            if (pts.isNotEmpty) ...[
              const SizedBox(height: 12),
              _WeightChart(points: pts),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                children: [
                  _LegendDot(color: scheme.primary, label: 'Daily'),
                  _LegendDot(color: scheme.tertiary, label: '7-day average'),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReminderSection extends StatelessWidget {
  const _ReminderSection({required this.stats});

  final ReminderStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final figures = [
      if (stats.onTimeRate case final rate?)
        ('${(rate * 100).round()}%', 'Done on time'),
      ('${stats.overdueNow}', 'Overdue now'),
      if (stats.medianDelayDays case final delay?)
        (_days(delay), 'Usual delay when late'),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (value, label) in figures)
                  Expanded(
                    child: _Figure(value: value, label: label),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Finished each week', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            SizedBox(
              height: 150,
              child: BarChart(
                BarChartData(
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: reminderAxisInterval(stats.completedPerWeek)
                            .toDouble(),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, _) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= stats.completedPerWeek.length) {
                            return const SizedBox.shrink();
                          }
                          final d = stats.completedPerWeek[idx].weekStart;
                          return Text(
                            DateFormat('d/M').format(d),
                            style: theme.textTheme.labelSmall,
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < stats.completedPerWeek.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: stats.completedPerWeek[i].count.toDouble(),
                            color: scheme.primary,
                            width: 14,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

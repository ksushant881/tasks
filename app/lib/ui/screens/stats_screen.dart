import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../../domain/wake/wake_rules.dart';
import '../clock_provider.dart';
import '../providers.dart';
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
    final settingsCfg = ref.watch(settingsStateProvider).valueOrNull;

    final habits = habitsAsync.valueOrNull ?? const <Habit>[];
    final entries = entriesAsync.valueOrNull ?? const <HabitEntry>[];
    final reminders = remindersAsync.valueOrNull ?? const <Reminder>[];

    final habitStats = computeHabitStats(
      habits: habits,
      entries: entries,
      now: now,
    );
    final wakeActive =
        settingsCfg != null &&
        isWakeFeatureActive(
          enabled: settingsCfg.wakeEnabled,
          wakeHabitId: settingsCfg.wakeHabitId,
          habits: habits,
        );
    final wakeHabitStats = wakeActive
        ? habitStats
              .where((s) => s.habit.id == settingsCfg.wakeHabitId)
              .firstOrNull
        : null;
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
        Row(
          children: [
            Text('Overview', style: Theme.of(context).textTheme.headlineSmall),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => YearInReviewScreen(year: reviewYear),
                  ),
                );
              },
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: Text('Year $reviewYear'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (wakeHabitStats != null) ...[
          _WakeUpStatsCard(stats: wakeHabitStats),
          const SizedBox(height: 16),
        ],
        Text('Habits', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (habitStats.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No check habits yet.'),
            ),
          )
        else
          for (final hs in habitStats) _HabitStatCard(stats: hs),
        const SizedBox(height: 16),
        Text('Weight', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _WeightSection(
          stats: weightStats,
          rangeDays: _weightRangeDays,
          onRangeChanged: (days) => setState(() => _weightRangeDays = days),
        ),
        const SizedBox(height: 16),
        Text('Reminders', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _ReminderSection(stats: reminderStats),
      ],
    );
  }
}

class _WakeUpStatsCard extends StatelessWidget {
  const _WakeUpStatsCard({required this.stats});

  final HabitStats stats;

  @override
  Widget build(BuildContext context) {
    final pct30 = stats.last30Pct == null
        ? '—'
        : '${(stats.last30Pct! * 100).round()}%';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Wake-up', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Streak: ${stats.currentStreak}d (best ${stats.bestStreak}d) · '
              '30d: $pct30 · Most missed: ${stats.mostMissedWeekday ?? '—'}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitStatCard extends StatelessWidget {
  const _HabitStatCard({required this.stats});

  final HabitStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String pct(double? v) => v == null ? '–' : '${(v * 100).round()}%';
    final weekPct = pct(stats.weekPct);
    final monthPct = pct(stats.monthPct);
    final last30Pct = pct(stats.last30Pct);
    final missed = stats.mostMissedWeekday ?? 'None';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${stats.habit.name}: $weekPct this week, streak ${stats.currentStreak}d',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Streak: ${stats.currentStreak}d (best ${stats.bestStreak}d) · '
              'Month: $monthPct · 30d: $last30Pct · Most missed: $missed',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            _MonthHeatmap(cells: stats.heatmap),
            const SizedBox(height: 6),
            const _HeatmapLegend(),
          ],
        ),
      ),
    );
  }
}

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

class _HeatmapLegend extends StatelessWidget {
  const _HeatmapLegend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    Widget item(String state, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: _heatColor(scheme, state),
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: scheme.outlineVariant, width: 0.5),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: style),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        item('done', 'Done'),
        item('missed', 'Missed'),
        item('skip', 'Skip'),
        item('none', 'Not yet / no data'),
      ],
    );
  }
}

class _MonthHeatmap extends StatelessWidget {
  const _MonthHeatmap({required this.cells});

  final List<HeatmapCell> cells;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxWeek = cells.isEmpty
        ? 0
        : cells.map((c) => c.weekIndex).reduce((a, b) => a > b ? a : b);
    final grid = <int, Map<int, HeatmapCell>>{};
    for (final c in cells) {
      grid.putIfAbsent(c.weekday, () => {})[c.weekIndex] = c;
    }

    Color colorFor(String state) => _heatColor(scheme, state);

    return Column(
      children: [
        for (var wd = 1; wd <= 7; wd++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Row(
              children: [
                for (var w = 0; w <= maxWeek; w++)
                  Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: grid[wd]?[w] != null
                          ? colorFor(grid[wd]![w]!.state)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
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

    String deltaText(double? d) {
      if (d == null) return '–';
      final sign = d >= 0 ? '+' : '';
      return '$sign${d.toStringAsFixed(2)} kg';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pts.isEmpty
                  ? 'No weight entries in the last $rangeDays days'
                  : 'Latest ${pts.last.value.toStringAsFixed(2)} kg · '
                        '7d: ${deltaText(stats?.change7d)} · '
                        '30d: ${deltaText(stats?.change30d)}',
              style: theme.textTheme.titleSmall,
            ),
            if (stats?.minValue != null && stats?.maxValue != null) ...[
              const SizedBox(height: 4),
              Text(
                'Min: ${stats!.minValue!.toStringAsFixed(2)} kg · '
                'Max: ${stats!.maxValue!.toStringAsFixed(2)} kg',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 30, label: Text('30d')),
                ButtonSegment(value: 90, label: Text('90d')),
                ButtonSegment(value: 365, label: Text('365d')),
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
    final onTime = stats.onTimeRate == null
        ? '–'
        : '${(stats.onTimeRate! * 100).round()}%';
    final delay = stats.medianDelayDays == null
        ? '–'
        : '${stats.medianDelayDays!.toStringAsFixed(1)}d';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'On-time: $onTime · Overdue: ${stats.overdueNow} · Median delay: $delay',
              style: theme.textTheme.titleSmall,
            ),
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

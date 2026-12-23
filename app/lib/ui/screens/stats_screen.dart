import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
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

    final habits = habitsAsync.valueOrNull ?? const <Habit>[];
    final entries = entriesAsync.valueOrNull ?? const <HabitEntry>[];
    final reminders = remindersAsync.valueOrNull ?? const <Reminder>[];

    final habitStats = computeHabitStats(
      habits: habits,
      entries: entries,
      now: now,
    );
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
                    builder: (_) => YearInReviewScreen(year: now.year),
                  ),
                );
              },
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: Text('Year ${now.year}'),
            ),
          ],
        ),
        const SizedBox(height: 16),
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
              SizedBox(
                height: 160,
                child: LineChart(
                  LineChartData(
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(
                      topTitles: AxisTitles(),
                      rightTitles: AxisTitles(),
                      bottomTitles: AxisTitles(),
                    ),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < pts.length; i++)
                            FlSpot(i.toDouble(), pts[i].value),
                        ],
                        color: scheme.primary,
                        dotData: const FlDotData(show: true),
                        isCurved: false,
                      ),
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < pts.length; i++)
                            FlSpot(i.toDouble(), pts[i].movingAvg7d),
                        ],
                        color: scheme.tertiary,
                        dotData: const FlDotData(show: false),
                        isCurved: true,
                      ),
                    ],
                  ),
                ),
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

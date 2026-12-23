import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';

/// Year-end view of all "good_thing" entries grouped by month.
class GoodThingsYearScreen extends ConsumerStatefulWidget {
  const GoodThingsYearScreen({required this.year, super.key});

  final int year;

  @override
  ConsumerState<GoodThingsYearScreen> createState() =>
      _GoodThingsYearScreenState();
}

class _GoodThingsYearScreenState extends ConsumerState<GoodThingsYearScreen> {
  late int _year = widget.year;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final entries =
        ref.watch(liveJournalEntriesProvider).valueOrNull ??
        const <JournalEntry>[];
    final habitEntries =
        ref.watch(habitEntriesProvider).valueOrNull ?? const <HabitEntry>[];
    final reminders =
        ref.watch(liveRemindersProvider).valueOrNull ?? const <Reminder>[];

    final minYear = earliestDataYear(
      now: now,
      entries: habitEntries,
      journalEntries: entries,
      reminders: reminders,
    );
    final maxYear = now.year;

    final prefix = '$_year-';
    final goodThings =
        entries
            .where(
              (e) =>
                  !e.deleted &&
                  e.kind == 'good_thing' &&
                  e.date.startsWith(prefix),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

    final byMonth = <int, List<JournalEntry>>{};
    for (final g in goodThings) {
      final dt = DateTime.tryParse(g.date);
      final month = dt?.month ?? 1;
      byMonth.putIfAbsent(month, () => []).add(g);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Good things $_year'),
        actions: [
          IconButton(
            tooltip: 'Previous year',
            onPressed: _year > minYear
                ? () => setState(() => _year -= 1)
                : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Next year',
            onPressed: _year < maxYear
                ? () => setState(() => _year += 1)
                : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: goodThings.isEmpty
          ? const Center(child: Text('No good things recorded yet this year.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final month in byMonth.keys.toList()..sort()) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 6),
                    child: Text(
                      DateFormat('MMMM').format(DateTime(_year, month)),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  for (final g in byMonth[month]!)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.favorite_outline),
                        title: Text(
                          g.text.isNotEmpty ? g.text : 'Transcribing...',
                        ),
                        subtitle: Text(g.date),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import 'good_things_year_screen.dart';

/// Annual summary screen for habits, weight, reminders, and good things.
class YearInReviewScreen extends ConsumerStatefulWidget {
  const YearInReviewScreen({required this.year, super.key});

  final int year;

  @override
  ConsumerState<YearInReviewScreen> createState() => _YearInReviewScreenState();
}

class _YearInReviewScreenState extends ConsumerState<YearInReviewScreen> {
  late int _year = widget.year;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final habits =
        ref.watch(activeHabitsProvider).valueOrNull ?? const <Habit>[];
    final entries =
        ref.watch(habitEntriesProvider).valueOrNull ?? const <HabitEntry>[];
    final reminders =
        ref.watch(liveRemindersProvider).valueOrNull ?? const <Reminder>[];
    final journalEntries =
        ref.watch(liveJournalEntriesProvider).valueOrNull ??
        const <JournalEntry>[];

    final minYear = earliestDataYear(
      now: now,
      entries: entries,
      journalEntries: journalEntries,
      reminders: reminders,
    );
    final maxYear = now.year;

    final journalDays = journalEntries
        .where((j) => !j.deleted && j.date.startsWith('$_year-'))
        .map((j) => j.date)
        .toSet()
        .length;

    final review = computeYearInReview(
      year: _year,
      now: now,
      habits: habits,
      entries: entries,
      reminders: reminders,
      journalDays: journalDays,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Year in review · $_year'),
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              title: const Text('Reminders completed'),
              trailing: Text(
                '${review.remindersDone}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              title: const Text('Journal days'),
              trailing: Text(
                '${review.journalDays}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => GoodThingsYearScreen(year: _year),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          if (review.weightStart != null && review.weightEnd != null)
            Card(
              child: ListTile(
                title: const Text('Weight'),
                subtitle: Text(
                  '${review.weightStart!.toStringAsFixed(2)} kg -> '
                  '${review.weightEnd!.toStringAsFixed(2)} kg',
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text('Best streaks', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          for (final e in review.bestStreaks.entries)
            Card(
              child: ListTile(
                title: Text(e.key),
                trailing: Text('${e.value} days'),
              ),
            ),
        ],
      ),
    );
  }
}

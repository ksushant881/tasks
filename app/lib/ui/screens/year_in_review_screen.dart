import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../providers.dart';
import 'good_things_year_screen.dart';

/// Annual summary screen for habits, weight, reminders, and good things.
class YearInReviewScreen extends ConsumerWidget {
  const YearInReviewScreen({required this.year, super.key});

  final int year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits =
        ref.watch(activeHabitsProvider).valueOrNull ?? const <Habit>[];
    final entries =
        ref.watch(habitEntriesProvider).valueOrNull ?? const <HabitEntry>[];
    final reminders =
        ref.watch(liveRemindersProvider).valueOrNull ?? const <Reminder>[];
    final journalEntries =
        ref.watch(liveJournalEntriesProvider).valueOrNull ??
        const <JournalEntry>[];
    final journalDays = journalEntries
        .where((j) => !j.deleted && j.date.startsWith('$year-'))
        .map((j) => j.date)
        .toSet()
        .length;

    final review = computeYearInReview(
      year: year,
      habits: habits,
      entries: entries,
      reminders: reminders,
      journalDays: journalDays,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Year in review · $year')),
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
                    builder: (_) => GoodThingsYearScreen(year: year),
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

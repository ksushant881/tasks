import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/reminder_tile.dart';
import '../widgets/snackbar_helper.dart';
import 'edit_screen.dart';

/// Upcoming reminders grouped by date.
class UpcomingScreen extends ConsumerWidget {
  const UpcomingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final todayStr = formatIsoDate(now);
    final groupedAsync = ref.watch(groupedRemindersProvider);

    return groupedAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (grouped) {
        if (grouped.upcoming.isEmpty) {
          return const Center(child: Text('Nothing upcoming'));
        }
        final byDate = <String, List<Reminder>>{};
        for (final r in grouped.upcoming) {
          byDate.putIfAbsent(r.dueDate ?? '', () => []).add(r);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            for (final entry in byDate.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  entry.key,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: Theme.of(context).colorScheme.primary),
                ),
              ),
              for (final r in entry.value)
                _interactiveTile(context, ref, r, todayStr),
            ],
          ],
        );
      },
    );
  }
}

/// Undated reminders ("Someday").
class SomedayScreen extends ConsumerWidget {
  const SomedayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final todayStr = formatIsoDate(now);
    final groupedAsync = ref.watch(groupedRemindersProvider);

    return groupedAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (grouped) {
        if (grouped.someday.isEmpty) {
          return const Center(child: Text('No someday reminders'));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            for (final r in grouped.someday)
              _interactiveTile(context, ref, r, todayStr),
          ],
        );
      },
    );
  }
}

/// Reminders completed within the last 30 days, with undo.
class DoneScreen extends ConsumerWidget {
  const DoneScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final todayStr = formatIsoDate(now);
    final groupedAsync = ref.watch(groupedRemindersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Done (last 30 days)')),
      body: groupedAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (grouped) {
          if (grouped.done.isEmpty) {
            return const Center(child: Text('No completed reminders'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final r in grouped.done)
                _interactiveTile(context, ref, r, todayStr),
            ],
          );
        },
      ),
    );
  }
}

Widget _interactiveTile(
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
      final wasDone = r.completedAt != null;
      await repo.toggleComplete(r);
      try {
        await bg.triggerImmediateSync();
      } on Exception {
        // Ignored in tests.
      }
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        wasDone ? 'Marked "${r.title}" open' : 'Completed "${r.title}"',
        actionLabel: 'Undo',
        onAction: () async {
          await repo.toggleComplete(
            wasDone
                ? r.copyWith(clearCompletedAt: true)
                : r.copyWith(completedAt: 1),
          );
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

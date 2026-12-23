import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/reminders/reminder_groups.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/habit_widgets.dart';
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
          return const _EmptyList(
            icon: Icons.event_available_outlined,
            text: 'Nothing upcoming',
          );
        }
        final byDate = <String, List<Reminder>>{};
        for (final r in grouped.upcoming) {
          byDate.putIfAbsent(r.dueDate ?? '', () => []).add(r);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          children: [
            for (final entry in byDate.entries) ...[
              SectionTitle(
                title: _dateHeader(entry.key, now),
                count: entry.value.length,
              ),
              ReminderCard(
                children: [
                  for (final r in entry.value)
                    _interactiveTile(
                      context,
                      ref,
                      r,
                      todayStr,
                      showDueDate: false,
                    ),
                ],
              ),
              const SizedBox(height: 16),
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
          return const _EmptyList(
            icon: Icons.inbox_outlined,
            text: 'No someday reminders',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            ReminderCard(
              children: [
                for (final r in grouped.someday)
                  _interactiveTile(context, ref, r, todayStr),
              ],
            ),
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
            return const _EmptyList(
              icon: Icons.history,
              text: 'No completed reminders',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ReminderCard(
                children: [
                  for (final r in grouped.done)
                    _interactiveTile(context, ref, r, todayStr),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

String _dateHeader(String iso, DateTime now) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final today = DateTime(now.year, now.month, now.day);
  final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
  final label = DateFormat('EEE d MMM').format(d);
  if (days == 1) return 'Tomorrow · $label';
  return label;
}

class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(height: 12),
          Text(text, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

Widget _interactiveTile(
  BuildContext context,
  WidgetRef ref,
  Reminder r,
  String todayStr, {
  bool showDueDate = true,
}) {
  return ReminderTile(
    reminder: r,
    todayStr: todayStr,
    showDueDate: showDueDate,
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

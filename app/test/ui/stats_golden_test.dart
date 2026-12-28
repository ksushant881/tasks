import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/domain/claude/claude_usage.dart';
import 'package:tasks/domain/reminders/reminder_groups.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/home_shell.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/year_in_review_screen.dart';

import '../helpers/golden_helper.dart';

List<Override> _statsOverrides() {
  final habits = [
    const Habit(
      id: 'gym',
      name: 'Gym',
      kind: 'check',
      position: 0,
      skipWeekdays: ['TUE'],
      updatedAt: 1000,
    ),
    const Habit(
      id: 'reading',
      name: 'Reading',
      kind: 'check',
      position: 1,
      updatedAt: 1000,
    ),
    const Habit(
      id: 'weight-kg',
      name: 'Weight (kg)',
      kind: 'number',
      position: 2,
      updatedAt: 1000,
    ),
  ];

  final entries = <HabitEntry>[];
  for (var i = 0; i < 90; i++) {
    final d = fixedTestNow.subtract(Duration(days: i));
    final iso = formatIsoDate(d);
    if (d.weekday != DateTime.tuesday && i % 4 != 0) {
      entries.add(
        HabitEntry(date: iso, habitId: 'gym', value: 'x', updatedAt: 1),
      );
    }
    if (i % 3 != 0) {
      entries.add(
        HabitEntry(date: iso, habitId: 'reading', value: 'x', updatedAt: 1),
      );
    }
    if (i % 2 == 0) {
      final w = (70.5 + (i * 0.03)).toStringAsFixed(2);
      entries.add(
        HabitEntry(date: iso, habitId: 'weight-kg', value: w, updatedAt: 1),
      );
    }
  }

  for (final (date, used) in [
    ('2026-12-05', '58'),
    ('2026-12-12', '84'),
    ('2026-12-19', '45'), // running week
  ]) {
    entries.add(
      HabitEntry(
        date: date,
        habitId: ClaudeWeeks.habitId,
        value: used,
        updatedAt: 1,
      ),
    );
  }
  final usage = ClaudeUsage(
    session: const ClaudeLimit(0, null, Duration(hours: 5)),
    week: ClaudeLimit(45, DateTime(2026, 12, 19, 12), const Duration(days: 7)),
    checkedAt: fixedTestNow,
  );

  final reminders = <Reminder>[
    for (var i = 0; i < 12; i++)
      Reminder(
        id: 'rem-$i',
        title: 'Task $i',
        dueDate: formatIsoDate(fixedTestNow.subtract(Duration(days: i * 4))),
        completedAt: fixedTestNow
            .subtract(Duration(days: i * 4 - (i % 3 == 0 ? 1 : 0)))
            .millisecondsSinceEpoch,
        updatedAt: 1,
      ),
  ];

  return [
    clockProvider.overrideWithValue(() => fixedTestNow),
    liveRemindersProvider.overrideWith((_) => Stream.value(reminders)),
    voiceNotesProvider.overrideWith((ref) => true),
    activeHabitsProvider.overrideWith((_) => Stream.value(habits)),
    claudeUsageProvider.overrideWith((_) => Stream.value(usage)),
    habitEntriesProvider.overrideWith((_) => Stream.value(entries)),
    liveJournalEntriesProvider.overrideWith((_) => Stream.value(const [])),
  ];
}

void main() {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 1.3]) {
      final suffix =
          '${brightness == Brightness.dark ? 'dark' : 'light'}_${scale == 1.0 ? '1x' : '1_3x'}';

      testWidgets('stats golden $suffix', (tester) async {
        await pumpGoldenScreen(
          tester,
          child: const HomeShell(initialIndex: 4),
          overrides: _statsOverrides(),
          brightness: brightness,
          textScale: scale,
        );
        await matchesTasksGolden(
          tester,
          find.byType(MaterialApp),
          'goldens/stats_$suffix.png',
        );
      });
    }
  }

  testWidgets('year in review renders summary', (tester) async {
    await pumpGoldenScreen(
      tester,
      child: const YearInReviewScreen(year: 2026),
      overrides: _statsOverrides(),
    );
    expect(find.text('Year in review · 2026'), findsOneWidget);
    expect(find.text('Reminders completed'), findsOneWidget);
  });
}

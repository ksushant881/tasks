import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/home_shell.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/edit_screen.dart';
import 'package:tasks/ui/screens/lists_screens.dart';
import 'package:tasks/ui/screens/quick_add_sheet.dart';
import 'package:tasks/ui/screens/settings_screen.dart';
import 'package:tasks/ui/widgets/weight_dialog.dart';

import '../helpers/golden_helper.dart';

List<Override> _fixtureOverrides() {
  final doneMs = fixedTestNow
      .subtract(const Duration(hours: 3))
      .millisecondsSinceEpoch;
  final reminders = [
    const Reminder(
      id: 'r1',
      title: 'Pay electricity bill',
      dueDate: '2026-12-17',
      updatedAt: 1000,
    ),
    const Reminder(
      id: 'r2',
      title: 'Call bank about card fee',
      dueDate: '2026-12-18',
      remindTime: '17:00',
      updatedAt: 1000,
    ),
    const Reminder(
      id: 'r3',
      title: 'Book health checkup',
      dueDate: '2026-12-18',
      updatedAt: 1000,
    ),
    const Reminder(
      id: 'r4',
      title: 'Weekly review + weigh-in',
      dueDate: '2026-12-19',
      updatedAt: 1000,
    ),
    const Reminder(
      id: 'r5',
      title: 'Organize desk drawers',
      someday: true,
      updatedAt: 1000,
    ),
    Reminder(
      id: 'r6',
      title: 'Order groceries',
      dueDate: '2026-12-18',
      completedAt: doneMs,
      updatedAt: 1000,
    ),
  ];

  const habits = [
    Habit(
      id: 'gym',
      name: 'Gym',
      kind: 'check',
      position: 0,
      skipWeekdays: ['TUE'],
      updatedAt: 1000,
    ),
    Habit(
      id: 'water',
      name: 'Water 2.5L',
      kind: 'check',
      position: 1,
      updatedAt: 1000,
    ),
    Habit(
      id: 'weight-kg',
      name: 'Weight (kg)',
      kind: 'number',
      position: 2,
      shortLabel: 'kg',
      updatedAt: 1000,
    ),
  ];

  const entries = [
    HabitEntry(date: '2026-12-18', habitId: 'gym', value: 'x', updatedAt: 1000),
    HabitEntry(
      date: '2026-12-18',
      habitId: 'weight-kg',
      value: '71.40',
      updatedAt: 1000,
    ),
    HabitEntry(
      date: '2026-12-17',
      habitId: 'water',
      value: 'x',
      updatedAt: 1000,
    ),
  ];

  final journalEntries = [
    JournalEntry(
      id: 'j1',
      kind: 'journal',
      date: '2026-12-18',
      createdAt: fixedTestNow
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch,
      text: 'Finished the evening run and cooked dinner at home.',
      audioId: 'a1',
      audioSeconds: 42,
      transcriptStatus: 'done',
      updatedAt: 1000,
    ),
    JournalEntry(
      id: 'j2',
      kind: 'good_thing',
      date: '2026-12-18',
      createdAt: fixedTestNow
          .subtract(const Duration(hours: 1))
          .millisecondsSinceEpoch,
      text: 'Caught up with an old college friend over coffee.',
      updatedAt: 1000,
    ),
  ];

  const settings = SettingsState(
    serverUrl: 'https://tasks.example.com',
    hasToken: true,
    defaultReminderTime: '09:00',
    eveningNudgeEnabled: true,
    eveningNudgeTime: '21:30',
    morningWeightNudgeEnabled: true,
    morningWeightNudgeTime: '08:00',
  );

  return [
    liveRemindersProvider.overrideWith((ref) => Stream.value(reminders)),
    voiceNotesProvider.overrideWith((ref) => true),
    activeHabitsProvider.overrideWith((ref) => Stream.value(habits)),
    claudeUsageProvider.overrideWith((_) => Stream.value(null)),
    habitEntriesProvider.overrideWith((ref) => Stream.value(entries)),
    liveJournalEntriesProvider.overrideWith(
      (ref) => Stream.value(journalEntries),
    ),
    settingsStateProvider.overrideWith((ref) async => settings),
  ];
}

void main() {
  final variants = [
    ('light_1x', Brightness.light, 1.0),
    ('light_1_3x', Brightness.light, 1.3),
    ('dark_1x', Brightness.dark, 1.0),
    ('dark_1_3x', Brightness.dark, 1.3),
  ];

  final tabs = <(String, int)>[
    ('today', 0),
    ('upcoming', 1),
    ('journal', 2),
    ('habits', 3),
  ];

  for (final (tabName, tabIndex) in tabs) {
    for (final (vName, brightness, scale) in variants) {
      testWidgets('screen golden $tabName $vName', (tester) async {
        await pumpGoldenScreen(
          tester,
          child: HomeShell(initialIndex: tabIndex),
          brightness: brightness,
          textScale: scale,
          overrides: _fixtureOverrides(),
        );
        await matchesTasksGolden(
          tester,
          find.byType(MaterialApp),
          'goldens/${tabName}_$vName.png',
        );
      });
    }
  }

  for (final (vName, brightness, scale) in variants) {
    testWidgets('screen golden someday $vName', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: Scaffold(
          appBar: AppBar(title: const Text('Someday')),
          body: const SomedayScreen(),
        ),
        brightness: brightness,
        textScale: scale,
        overrides: _fixtureOverrides(),
      );
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/someday_$vName.png',
      );
    });
  }

  for (final (vName, brightness, scale) in variants) {
    testWidgets('screen golden settings $vName', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: const SettingsScreen(),
        ),
        brightness: brightness,
        textScale: scale,
        overrides: _fixtureOverrides(),
      );
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/settings_$vName.png',
      );
    });
  }

  for (final (vName, brightness, scale) in variants) {
    testWidgets('screen golden done $vName', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: const DoneScreen(),
        brightness: brightness,
        textScale: scale,
        overrides: _fixtureOverrides(),
      );
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/done_$vName.png',
      );
    });

    testWidgets('screen golden edit $vName', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: const EditReminderScreen(
          reminder: Reminder(
            id: 'r2',
            title: 'Call bank about card fee',
            notes: 'Ask about annual fee waiver',
            dueDate: '2026-12-18',
            remindTime: '17:00',
            updatedAt: 1000,
          ),
        ),
        brightness: brightness,
        textScale: scale,
        overrides: _fixtureOverrides(),
      );
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/edit_$vName.png',
      );
    });

    testWidgets('screen golden quick_add $vName', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: const Scaffold(body: QuickAddSheet()),
        brightness: brightness,
        textScale: scale,
        overrides: _fixtureOverrides(),
      );
      await tester.enterText(
        find.byType(TextField),
        'Call bank tomorrow at 5pm',
      );
      await tester.pumpAndSettle();
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/quick_add_$vName.png',
      );
    });

    testWidgets('screen golden weight_dialog $vName', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: const Scaffold(
          body: WeightDialog(
            habitName: 'Weight (kg)',
            initialValue: 71.40,
            recentValues: [71.2, 71.4, 71.3],
          ),
        ),
        brightness: brightness,
        textScale: scale,
        overrides: _fixtureOverrides(),
      );
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/weight_dialog_$vName.png',
      );
    });
  }

  testWidgets('QuickAdd disables Save when title is empty', (tester) async {
    await pumpGoldenScreen(
      tester,
      child: const Scaffold(body: QuickAddSheet()),
      overrides: _fixtureOverrides(),
    );
    final saveButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save'),
    );
    expect(saveButton.onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'tomorrow');
    await tester.pump();
    final saveAfterDateOnly = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save'),
    );
    expect(saveAfterDateOnly.onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Pay rent tomorrow');
    await tester.pump();
    final saveWithTitle = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save'),
    );
    expect(saveWithTitle.onPressed, isNotNull);
  });

  testWidgets('WeightDialog steps 0.05 and guards >3 kg deviation', (
    tester,
  ) async {
    String? result;
    await pumpGoldenScreen(
      tester,
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showDialog<String>(
                context: context,
                builder: (_) => const WeightDialog(
                  habitName: 'Weight (kg)',
                  initialValue: 71.40,
                  recentValues: [71.2, 71.4, 71.3],
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
      overrides: _fixtureOverrides(),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Increase by 0.05'));
    await tester.pump();
    expect(find.text('71.45'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '61.4');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Save 61.4 kg?'), findsOneWidget);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(result, equals('61.40'));
  });
}

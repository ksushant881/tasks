import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/settings_screen.dart';
import 'package:tasks/ui/screens/stats_screen.dart';
import 'package:tasks/ui/theme/app_theme.dart';

void main() {
  testWidgets('Settings Wake-up section shows computed bedtime and reminder', (
    tester,
  ) async {
    const habits = [
      Habit(
        id: 'wake-up',
        name: 'Wake up',
        kind: 'check',
        position: 0,
        updatedAt: 1,
      ),
    ];
    const cfg = SettingsState(
      serverUrl: '',
      hasToken: false,
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: true,
      eveningNudgeTime: '21:30',
      morningWeightNudgeEnabled: true,
      morningWeightNudgeTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: 'wake-up',
      wakeGoalTime: '06:30',
      wakeGraceMinutes: 15,
      wakeSleepMinutes: 480,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeHabitsProvider.overrideWith((_) => Stream.value(habits)),
          settingsStateProvider.overrideWith((_) async => cfg),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Bedtime 22:30, reminder 22:00'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Wake-up'), findsOneWidget);
    expect(find.text('Bedtime 22:30, reminder 22:00'), findsOneWidget);
  });

  testWidgets('StatsScreen shows Wake-up card when wake feature is active', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 24, 8, 0);
    const habits = [
      Habit(
        id: 'wake-up',
        name: 'Wake up',
        kind: 'check',
        position: 0,
        updatedAt: 1,
      ),
    ];
    const entries = [
      HabitEntry(
        date: '2026-12-24',
        habitId: 'wake-up',
        value: 'x',
        updatedAt: 1,
      ),
      HabitEntry(
        date: '2026-12-23',
        habitId: 'wake-up',
        value: 'x',
        updatedAt: 1,
      ),
    ];
    const cfg = SettingsState(
      serverUrl: '',
      hasToken: false,
      defaultReminderTime: '09:00',
      eveningNudgeEnabled: true,
      eveningNudgeTime: '21:30',
      morningWeightNudgeEnabled: true,
      morningWeightNudgeTime: '08:00',
      wakeEnabled: true,
      wakeHabitId: 'wake-up',
      wakeGoalTime: '06:30',
      wakeGraceMinutes: 15,
      wakeSleepMinutes: 480,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          activeHabitsProvider.overrideWith((_) => Stream.value(habits)),
          habitEntriesProvider.overrideWith((_) => Stream.value(entries)),
          liveRemindersProvider.overrideWith(
            (_) => Stream.value(const <Reminder>[]),
          ),
          liveJournalEntriesProvider.overrideWith(
            (_) => Stream.value(const <JournalEntry>[]),
          ),
          settingsStateProvider.overrideWith((_) async => cfg),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: StatsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Wake-up'), findsOneWidget);
    expect(
      find.text('Streak: 2d (best 2d) · 30d: 100% · Most missed: —'),
      findsOneWidget,
    );
  });
}

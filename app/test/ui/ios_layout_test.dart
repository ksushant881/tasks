import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/data/widget/widget_bridge.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/home_shell.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/quick_add_sheet.dart';
import 'package:tasks/ui/screens/settings_screen.dart';
import 'package:tasks/ui/theme/app_theme.dart';

import '../helpers/golden_helper.dart';

List<Override> _iosOverrides() {
  final doneMs = fixedTestNow
      .subtract(const Duration(hours: 2))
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
    Reminder(
      id: 'r3',
      title: 'Order groceries',
      dueDate: '2026-12-18',
      completedAt: doneMs,
      updatedAt: 1000,
    ),
  ];
  const habits = [
    Habit(
      id: 'wake-up',
      name: 'Wake up',
      kind: 'check',
      position: 0,
      updatedAt: 1000,
    ),
    Habit(
      id: 'swim',
      name: 'Swim',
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
    HabitEntry(
      date: '2026-12-18',
      habitId: 'wake-up',
      value: 'x',
      updatedAt: 1000,
    ),
    HabitEntry(
      date: '2026-12-18',
      habitId: 'weight-kg',
      value: '71.40',
      updatedAt: 1000,
    ),
  ];
  final journals = [
    JournalEntry(
      id: 'j1',
      kind: 'good_thing',
      date: '2026-12-18',
      createdAt: fixedTestNow
          .subtract(const Duration(hours: 1))
          .millisecondsSinceEpoch,
      text: 'Morning swim went smoothly.',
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
    exactAlarmsDenied: true,
  );
  return [
    clockProvider.overrideWithValue(() => fixedTestNow),
    liveRemindersProvider.overrideWith((_) => Stream.value(reminders)),
    activeHabitsProvider.overrideWith((_) => Stream.value(habits)),
    habitEntriesProvider.overrideWith((_) => Stream.value(entries)),
    liveJournalEntriesProvider.overrideWith((_) => Stream.value(journals)),
    settingsStateProvider.overrideWith((_) async => settings),
  ];
}

Future<void> _pumpIphoneScreen(
  WidgetTester tester, {
  required Widget child,
  double bottomViewInset = 0,
}) async {
  await loadAppFonts();
  tester.view.physicalSize = const Size(402 * 3, 874 * 3);
  tester.view.devicePixelRatio = 3.0;
  tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  tester.view.viewInsets = FakeViewPadding(bottom: bottomViewInset * 3);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
    tester.view.resetViewPadding();
    tester.view.resetViewInsets();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: _iosOverrides(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Settings hides Android-only widget and exact-alarm rows on iOS',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await _pumpIphoneScreen(
        tester,
        child: Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: const SettingsScreen(),
        ),
      );
      expect(find.text('Add widget to home screen'), findsNothing);
      expect(find.textContaining('Exact alarms are disabled'), findsNothing);
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/ios_settings.png',
      );
    },
  );

  testWidgets('WidgetBridge is a no-op on iOS and never calls HomeWidget', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    var channelCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          channelCalls++;
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
    });

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await WidgetBridge.initialize();
    await WidgetBridge.pushSnapshot(
      db: db,
      settings: AppSettingsStore(db),
      now: () => fixedTestNow,
    );
    await WidgetBridge.requestPinWidget();
    expect(channelCalls, equals(0));
  });

  testWidgets('iPhone 402x874 goldens for Today, Habits, Journal, QuickAdd', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await _pumpIphoneScreen(
      tester,
      child: const HomeShell(key: ValueKey(0), initialIndex: 0),
    );
    await matchesTasksGolden(
      tester,
      find.byType(MaterialApp),
      'goldens/ios_today.png',
    );

    await _pumpIphoneScreen(
      tester,
      child: const HomeShell(key: ValueKey(3), initialIndex: 3),
    );
    await matchesTasksGolden(
      tester,
      find.byType(MaterialApp),
      'goldens/ios_habits.png',
    );

    await _pumpIphoneScreen(
      tester,
      child: const HomeShell(key: ValueKey(2), initialIndex: 2),
    );
    await matchesTasksGolden(
      tester,
      find.byType(MaterialApp),
      'goldens/ios_journal.png',
    );

    await _pumpIphoneScreen(
      tester,
      bottomViewInset: 300,
      child: const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Material(child: QuickAddSheet()),
        ),
      ),
    );
    expect(find.text('Save'), findsOneWidget);
    await matchesTasksGolden(
      tester,
      find.byType(MaterialApp),
      'goldens/ios_quick_add.png',
    );
  });
}

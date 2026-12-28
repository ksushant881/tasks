import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/good_things_year_screen.dart';
import 'package:tasks/ui/screens/journal_screen.dart';
import 'package:tasks/ui/screens/stats_screen.dart';
import 'package:tasks/ui/screens/year_in_review_screen.dart';
import 'package:tasks/ui/theme/app_theme.dart';

List<Override> _overrides(DateTime now) {
  const habits = [
    Habit(
      id: 'reading',
      name: 'Reading',
      kind: 'check',
      position: 0,
      updatedAt: 1,
    ),
  ];
  const entries = [
    HabitEntry(
      date: '2025-06-15',
      habitId: 'reading',
      value: 'x',
      updatedAt: 1,
    ),
    HabitEntry(
      date: '2026-12-20',
      habitId: 'reading',
      value: 'x',
      updatedAt: 1,
    ),
  ];
  final journalEntries = [
    JournalEntry(
      id: 'g1',
      kind: 'good_thing',
      date: '2025-08-01',
      createdAt: DateTime(2025, 8, 1, 20).millisecondsSinceEpoch,
      text: 'Summer trip',
      updatedAt: 1,
    ),
    JournalEntry(
      id: 'g2',
      kind: 'good_thing',
      date: '2026-12-20',
      createdAt: DateTime(2026, 12, 20, 20).millisecondsSinceEpoch,
      text: 'Winter walk',
      updatedAt: 1,
    ),
  ];

  return [
    claudeUsageProvider.overrideWith((_) => Stream.value(null)),
    clockProvider.overrideWithValue(() => now),
    activeHabitsProvider.overrideWith((_) => Stream.value(habits)),
    habitEntriesProvider.overrideWith((_) => Stream.value(entries)),
    liveRemindersProvider.overrideWith((_) => Stream.value(const <Reminder>[])),
    liveJournalEntriesProvider.overrideWith(
      (_) => Stream.value(journalEntries),
    ),
  ];
}

Widget _wrap(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(theme: AppTheme.light(), home: child),
  );
}

void main() {
  final jan1 = DateTime(2027, 1, 1, 9, 0);

  testWidgets('Stats and Journal buttons label previous year on 1 Jan', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const Scaffold(body: StatsScreen()), _overrides(jan1)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Year 2026'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Year 2026'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(const Scaffold(body: JournalScreen()), _overrides(jan1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Good things 2026'), findsOneWidget);
  });

  testWidgets('YearInReviewScreen switches years and stops at bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const YearInReviewScreen(year: 2026), _overrides(jan1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Year in review · 2026'), findsOneWidget);

    expect(find.byTooltip('Previous year'), findsOneWidget);
    expect(find.byTooltip('Next year'), findsOneWidget);
    final prevBtn = find.widgetWithIcon(IconButton, Icons.chevron_left);
    final nextBtn = find.widgetWithIcon(IconButton, Icons.chevron_right);

    await tester.tap(prevBtn);
    await tester.pumpAndSettle();
    expect(find.text('Year in review · 2025'), findsOneWidget);
    expect(tester.widget<IconButton>(prevBtn).onPressed, isNull);

    await tester.tap(nextBtn);
    await tester.pumpAndSettle();
    expect(find.text('Year in review · 2026'), findsOneWidget);

    await tester.tap(nextBtn);
    await tester.pumpAndSettle();
    expect(find.text('Year in review · 2027'), findsOneWidget);
    expect(tester.widget<IconButton>(nextBtn).onPressed, isNull);
  });

  testWidgets('GoodThingsYearScreen switches years and stops at bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const GoodThingsYearScreen(year: 2026), _overrides(jan1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Good things 2026'), findsOneWidget);
    expect(find.text('Winter walk'), findsOneWidget);

    expect(find.byTooltip('Previous year'), findsOneWidget);
    expect(find.byTooltip('Next year'), findsOneWidget);
    final prevBtn = find.widgetWithIcon(IconButton, Icons.chevron_left);
    final nextBtn = find.widgetWithIcon(IconButton, Icons.chevron_right);

    await tester.tap(prevBtn);
    await tester.pumpAndSettle();
    expect(find.text('Good things 2025'), findsOneWidget);
    expect(find.text('Summer trip'), findsOneWidget);
    expect(tester.widget<IconButton>(prevBtn).onPressed, isNull);

    await tester.tap(nextBtn);
    await tester.pumpAndSettle();
    await tester.tap(nextBtn);
    await tester.pumpAndSettle();
    expect(find.text('Good things 2027'), findsOneWidget);
    expect(tester.widget<IconButton>(nextBtn).onPressed, isNull);
  });
}

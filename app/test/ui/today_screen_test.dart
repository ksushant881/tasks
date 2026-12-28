import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/today_screen.dart';
import 'package:tasks/ui/widgets/reminder_tile.dart';

import '../helpers/golden_helper.dart';

void main() {
  Future<void> pump(WidgetTester tester, {required int reminders}) =>
      pumpGoldenScreen(
        tester,
        child: const Scaffold(body: TodayScreen()),
        size: const Size(400, 1600),
        overrides: [
          liveRemindersProvider.overrideWith(
            (_) => Stream.value([
              for (var i = 0; i < reminders; i++)
                Reminder(
                  id: 'r$i',
                  title: 'Reminder $i',
                  dueDate: i == 0 ? '2026-12-17' : '2026-12-18',
                  updatedAt: 1,
                ),
            ]),
          ),
          activeHabitsProvider.overrideWith(
            (_) => Stream.value(const [
              Habit(
                id: 'a',
                name: 'Swim',
                kind: 'check',
                position: 0,
                updatedAt: 1,
              ),
              Habit(
                id: 'b',
                name: 'No sugar',
                kind: 'check',
                position: 1,
                updatedAt: 1,
              ),
            ]),
          ),
          habitEntriesProvider.overrideWith(
            (_) => Stream.value(const [
              HabitEntry(
                date: '2026-12-18',
                habitId: 'b',
                value: 'x',
                updatedAt: 1,
              ),
            ]),
          ),
          claudeUsageProvider.overrideWith((_) => Stream.value(null)),
        ],
      );

  testWidgets('shows 5 reminders, the rest on a tap', (tester) async {
    await pump(tester, reminders: 8);
    expect(find.byType(ReminderTile), findsNWidgets(5));
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('8 left · 1 overdue'), findsOneWidget);

    await tester.tap(find.text('Show 3 more'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderTile), findsNWidgets(8));
  });

  testWidgets('6 reminders are all shown', (tester) async {
    await pump(tester, reminders: 6);
    expect(find.byType(ReminderTile), findsNWidgets(6));
    expect(find.textContaining('more'), findsNothing);
  });

  testWidgets('a done habit shows only after Show all', (tester) async {
    await pump(tester, reminders: 0);
    expect(find.text('1 of 2 habits done'), findsOneWidget);
    expect(find.text('Swim'), findsOneWidget);
    expect(find.text('No sugar'), findsNothing);

    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('No sugar'), findsOneWidget);
  });
}

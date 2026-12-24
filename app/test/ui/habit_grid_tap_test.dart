import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/sync/background_sync.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/habits_screen.dart';
import 'package:tasks/ui/theme/app_theme.dart';

void main() {
  testWidgets('tapping a past day in the 7-day grid ticks that day', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 24, 14, 0);
    const habit = Habit(
      id: 'swim',
      name: 'Swim',
      kind: 'check',
      position: 0,
      updatedAt: 1,
    );
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(
      () => db.applySyncResult(const SyncResponse(cursor: 1, habits: [habit])),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          databaseProvider.overrideWithValue(db),
          backgroundSyncProvider.overrideWithValue(_NoSync()),
          activeHabitsProvider.overrideWith((_) => Stream.value([habit])),
          habitEntriesProvider.overrideWith(
            (_) => Stream.value(const <HabitEntry>[]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: HabitsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cell = find.bySemanticsLabel('Tick Swim on 2026-12-23');
    await tester.scrollUntilVisible(
      cell,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(cell);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();

    final entries = await tester.runAsync(db.getAllHabitEntries);
    expect(
      entries!.where((e) => e.habitId == 'swim').map((e) => (e.date, e.value)),
      [('2026-12-23', 'x')],
    );
  });
}

class _NoSync extends BackgroundSyncScheduler {
  @override
  Future<void> triggerImmediateSync() async {}
}

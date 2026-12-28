import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/data/db/app_database.dart';
import 'package:tasks/data/settings/app_settings.dart';
import 'package:tasks/domain/claude/claude_usage.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:tasks/main.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/home_shell.dart';
import 'package:tasks/ui/providers.dart';
import 'package:tasks/ui/screens/quick_add_sheet.dart';
import 'package:tasks/ui/theme/app_theme.dart';
import 'package:tasks/ui/widgets/weight_dialog.dart';

const _record = MethodChannel('com.llfbandit.record/messages');

Future<void> _pumpApp(
  WidgetTester tester, {
  bool voiceNotes = true,
  DateTime Function()? clock,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await AppSettingsStore(db).setVoiceNotes(voiceNotes);
  const weight = Habit(
    id: 'weight-kg',
    name: 'Weight (kg)',
    kind: 'number',
    position: 0,
    updatedAt: 1,
  );
  await db.applySyncResult(const SyncResponse(cursor: 1, habits: [weight]));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (clock != null) clockProvider.overrideWithValue(clock),
        databaseProvider.overrideWithValue(db),
        activeHabitsProvider.overrideWith((_) => Stream.value([weight])),
        liveRemindersProvider.overrideWith((_) => Stream.value([])),
        claudeUsageProvider.overrideWith(
          (_) => Stream.value(
            ClaudeUsage(
              session: ClaudeLimit(
                30,
                DateTime(2026, 12, 28, 22, 30),
                const Duration(hours: 5),
              ),
              week: ClaudeLimit(
                31,
                DateTime(2027, 1, 2, 12, 30),
                const Duration(days: 7),
              ),
              checkedAt: DateTime(2026, 12, 28, 21, 7),
            ),
          ),
        ),
        habitEntriesProvider.overrideWith((_) => Stream.value([])),
        liveJournalEntriesProvider.overrideWith((_) => Stream.value([])),
      ],
      child: const TasksApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openLink(WidgetTester tester, String link) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': link}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  late List<String> recorderCalls;
  setUp(() {
    recorderCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_record, (call) async {
          recorderCalls.add(call.method);
          return call.method == 'hasPermission' ? false : null;
        });
  });

  testWidgets('Today shows the Claude limits', (tester) async {
    await _pumpApp(tester, clock: () => DateTime(2026, 12, 28, 21, 7));
    expect(find.text('5 hours: 70% left'), findsOneWidget);
    expect(find.text('Week: 69% left'), findsOneWidget);
    expect(find.textContaining('checked'), findsNothing);
    await tester.tap(find.text('Claude limits'));
    await tester.pumpAndSettle();
    expect(find.textContaining('checked'), findsOneWidget);
  });

  testWidgets('the colours follow the time of day', (tester) async {
    var now = DateTime(2026, 12, 28, 16, 59);
    await _pumpApp(tester, clock: () => now);
    Color accent() =>
        Theme.of(tester.element(find.byType(HomeShell))).colorScheme.primary;
    Color of(DayPart part) => AppTheme.light(part).colorScheme.primary;
    expect(accent(), of(DayPart.day));

    now = DateTime(2026, 12, 28, 17);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(accent(), of(DayPart.evening));

    // Asleep over the next change: caught up when the app is opened again.
    now = DateTime(2026, 12, 29, 7);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(accent(), of(DayPart.morning));
  });

  testWidgets('+ opens quick add, once', (tester) async {
    await _pumpApp(tester);
    await _openLink(tester, 'tasks://add');
    await _openLink(tester, 'tasks://add');
    expect(find.byType(QuickAddSheet), findsOneWidget);
  });

  testWidgets('the same button works again after closing', (tester) async {
    await _pumpApp(tester);
    await _openLink(tester, 'tasks://add');
    Navigator.of(tester.element(find.byType(QuickAddSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(QuickAddSheet), findsNothing);
    await _openLink(tester, 'tasks://add');
    expect(find.byType(QuickAddSheet), findsOneWidget);
  });

  testWidgets('weight opens the weight dialog', (tester) async {
    await _pumpApp(tester);
    await _openLink(tester, 'tasks://weight?id=weight-kg');
    expect(find.byType(WeightDialog), findsOneWidget);
  });

  testWidgets('mic opens the journal and starts recording', (tester) async {
    await _pumpApp(tester);
    await _openLink(tester, 'tasks://journal/record');
    expect(find.text('Voice or text journal'), findsOneWidget);
    expect(recorderCalls, contains('hasPermission'));
  });

  testWidgets('voice notes off: no mic, no recording, text stays', (
    tester,
  ) async {
    await _pumpApp(tester, voiceNotes: false);
    await _openLink(tester, 'tasks://journal/record');
    expect(find.text('Save text'), findsOneWidget);
    expect(find.text('Record voice'), findsNothing);
    for (final mic in [Icons.mic, Icons.mic_none_outlined]) {
      expect(find.byIcon(mic, skipOffstage: false), findsNothing);
    }
    expect(recorderCalls, isNot(contains('hasPermission')));
  });

  testWidgets('cold start with a link opens the shell and the sheet', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue =
        'tasks://journal/record';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await _pumpApp(tester);
    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.text('Voice or text journal'), findsOneWidget);
  });
}

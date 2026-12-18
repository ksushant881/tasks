import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'core/clock.dart';
import 'data/db/app_database.dart';
import 'data/repositories/tasks_repository.dart';
import 'data/sync/background_sync.dart';
import 'data/widget/widget_bridge.dart';
import 'domain/reminders/reminder_groups.dart';
import 'ui/home_shell.dart';
import 'ui/providers.dart';
import 'ui/screens/quick_add_sheet.dart';
import 'ui/theme/app_theme.dart';
import 'ui/widgets/weight_dialog.dart';

/// Registers bundled font licences so they appear on the app's licences page.
void registerAppLicenses() {
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/roboto_license.txt',
    );
    yield LicenseEntryWithLineBreaks(['Roboto'], license);
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
  await WidgetBridge.initialize();
  final bg = BackgroundSyncScheduler();
  await bg.initialize();
  await bg.triggerImmediateSync();
  runApp(const ProviderScope(child: TasksApp()));
}

/// Transparent overlay entrypoint launched by the widget's `+` button.
@pragma('vm:entry-point')
Future<void> quickAddMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
  await WidgetBridge.initialize();
  runApp(const ProviderScope(child: _QuickAddOverlayApp()));
}

/// Transparent overlay entrypoint launched by the widget's weight chip.
@pragma('vm:entry-point')
Future<void> weightMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
  await WidgetBridge.initialize();
  final habitId =
      await HomeWidget.getWidgetData<String>('overlay_habit_id') ?? 'weight-kg';
  final habitName =
      await HomeWidget.getWidgetData<String>('overlay_habit_name') ??
      'Weight (kg)';
  final initialRaw =
      await HomeWidget.getWidgetData<String>('overlay_initial_value') ?? '70.0';

  final db = AppDatabase(openAppDatabase());
  final entries = await db.getAllHabitEntries();
  final recent = entries
      .where((e) => e.habitId == habitId)
      .map((e) => double.tryParse(e.value))
      .whereType<double>()
      .take(7)
      .toList();
  await db.close();

  final initial =
      double.tryParse(initialRaw) ?? (recent.isNotEmpty ? recent.first : 70.0);

  runApp(
    ProviderScope(
      child: _WeightOverlayApp(
        habitId: habitId,
        habitName: habitName,
        initialValue: initial,
        recentValues: recent,
      ),
    ),
  );
}

/// Root widget for the Tasks application.
class TasksApp extends StatelessWidget {
  const TasksApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tasks',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const HomeShell(),
    );
  }
}

class _QuickAddOverlayApp extends StatelessWidget {
  const _QuickAddOverlayApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const _QuickAddOverlayHost(),
    );
  }
}

class _QuickAddOverlayHost extends ConsumerStatefulWidget {
  const _QuickAddOverlayHost();

  @override
  ConsumerState<_QuickAddOverlayHost> createState() =>
      _QuickAddOverlayHostState();
}

class _QuickAddOverlayHostState extends ConsumerState<_QuickAddOverlayHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final db = ref.read(databaseProvider);
      final settings = ref.read(settingsStoreProvider);
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => QuickAddSheet(
          onSaved: () async {
            await WidgetBridge.pushSnapshot(
              db: db,
              settings: settings,
              now: systemNow,
            );
          },
        ),
      );
      await SystemNavigator.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(backgroundColor: Colors.transparent);
  }
}

class _WeightOverlayApp extends StatelessWidget {
  const _WeightOverlayApp({
    required this.habitId,
    required this.habitName,
    required this.initialValue,
    required this.recentValues,
  });

  final String habitId;
  final String habitName;
  final double initialValue;
  final List<double> recentValues;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: _WeightOverlayHost(
        habitId: habitId,
        habitName: habitName,
        initialValue: initialValue,
        recentValues: recentValues,
      ),
    );
  }
}

class _WeightOverlayHost extends ConsumerStatefulWidget {
  const _WeightOverlayHost({
    required this.habitId,
    required this.habitName,
    required this.initialValue,
    required this.recentValues,
  });

  final String habitId;
  final String habitName;
  final double initialValue;
  final List<double> recentValues;

  @override
  ConsumerState<_WeightOverlayHost> createState() => _WeightOverlayHostState();
}

class _WeightOverlayHostState extends ConsumerState<_WeightOverlayHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final db = ref.read(databaseProvider);
      final settings = ref.read(settingsStoreProvider);
      final bg = ref.read(backgroundSyncProvider);
      final value = await showDialog<String>(
        context: context,
        builder: (_) => WeightDialog(
          habitName: widget.habitName,
          initialValue: widget.initialValue,
          recentValues: widget.recentValues,
        ),
      );
      if (value != null && value.isNotEmpty) {
        final now = systemNow();
        final repo = TasksRepository(db: db, now: () => now);
        await repo.setHabitValue(
          date: formatIsoDate(now),
          habitId: widget.habitId,
          value: value,
        );
        await WidgetBridge.pushSnapshot(
          db: db,
          settings: settings,
          now: () => now,
        );
        try {
          await bg.triggerImmediateSync();
        } on Exception {
          // Ignored if WorkManager is unavailable.
        }
      }
      await SystemNavigator.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(backgroundColor: Colors.transparent);
  }
}

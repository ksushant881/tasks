import 'dart:async';
import 'dart:convert';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
// Needed to adapt dynamic_color's Flutter ColorScheme to material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'core/clock.dart';
import 'data/db/app_database.dart';
import 'data/notifications/notification_service.dart';
import 'data/repositories/tasks_repository.dart';
import 'data/settings/app_settings.dart';
import 'data/sync/background_sync.dart';
import 'data/widget/widget_bridge.dart';
import 'domain/reminders/reminder_groups.dart';
import 'domain/sync/models.dart';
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

Future<void> _rebuildAlarmsOnStart() async {
  final db = AppDatabase(openAppDatabase());
  try {
    await NotificationService().rebuildAlarms(
      db: db,
      settingsStore: AppSettingsStore(db),
      now: systemNow,
    );
  } on Object {
    // Ignore platform/permission errors during early startup.
  } finally {
    await db.close();
  }
}

const String _seedB64 = String.fromEnvironment('TASKS_SEED_B64');

Future<void> _seedFromEnvIfPresent() async {
  if (_seedB64.isEmpty) return;
  final db = AppDatabase(openAppDatabase());
  try {
    final decoded = utf8.decode(base64Decode(_seedB64));
    final data = jsonDecode(decoded) as Map<String, dynamic>;
    final resp = SyncResponse.fromJson(data);
    await db.applySyncResult(resp);
    await db.setMeta('server_url', 'https://tasks.selfhostit.dev');
    await AppSettingsStore(db).setToken('demo');
    await WidgetBridge.pushSnapshot(
      db: db,
      settings: AppSettingsStore(db),
      now: systemNow,
    );
  } finally {
    await db.close();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
  await WidgetBridge.initialize();
  await _seedFromEnvIfPresent();
  final bg = BackgroundSyncScheduler();
  await bg.initialize();
  await bg.triggerImmediateSync();
  unawaited(_rebuildAlarmsOnStart());
  runApp(const ProviderScope(child: TasksApp()));
}

/// Transparent overlay entrypoint launched by the widget's `+` button.
@pragma('vm:entry-point')
Future<void> quickAddMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
  runApp(const ProviderScope(child: _QuickAddOverlayApp()));
}

/// Transparent overlay entrypoint launched by the widget's weight chip.
@pragma('vm:entry-point')
Future<void> weightMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAppLicenses();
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

ColorScheme? _toAppScheme(m.ColorScheme? dynamicScheme) {
  if (dynamicScheme == null) return null;
  return ColorScheme.fromSeed(
    seedColor: dynamicScheme.primary,
    brightness: dynamicScheme.brightness,
  );
}

/// Root widget for the Tasks application.
class TasksApp extends ConsumerStatefulWidget {
  const TasksApp({super.key});

  @override
  ConsumerState<TasksApp> createState() => _TasksAppState();
}

class _TasksAppState extends ConsumerState<TasksApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Pick up habit ticks and completions made from the home-screen widget
    // while the app was in the background.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(databaseProvider).refreshAfterExternalWrites(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return MaterialApp(
          title: 'Tasks',
          theme: AppTheme.light(dynamicScheme: _toAppScheme(lightDynamic)),
          darkTheme: AppTheme.dark(dynamicScheme: _toAppScheme(darkDynamic)),
          home: const HomeShell(),
        );
      },
    );
  }
}

class _QuickAddOverlayApp extends StatelessWidget {
  const _QuickAddOverlayApp();

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(dynamicScheme: _toAppScheme(lightDynamic)),
          darkTheme: AppTheme.dark(dynamicScheme: _toAppScheme(darkDynamic)),
          home: const _QuickAddOverlayHost(),
        );
      },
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
            try {
              await NotificationService().rebuildAlarms(
                db: db,
                settingsStore: settings,
                now: systemNow,
              );
            } on Object {
              // Ignored if notification permission/channel unavailable.
            }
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
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(dynamicScheme: _toAppScheme(lightDynamic)),
          darkTheme: AppTheme.dark(dynamicScheme: _toAppScheme(darkDynamic)),
          home: _WeightOverlayHost(
            habitId: habitId,
            habitName: habitName,
            initialValue: initialValue,
            recentValues: recentValues,
          ),
        );
      },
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

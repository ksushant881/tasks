import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/reminders/reminder_groups.dart';
import 'clock_provider.dart';
import 'providers.dart';
import 'screens/habits_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/lists_screens.dart';
import 'screens/quick_add_sheet.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/today_screen.dart';
import 'widgets/habit_widgets.dart';

/// Main navigation shell for Tasks (Today, Upcoming, Journal, Habits, Stats).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late int _index;
  bool _linkOpen = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
  }

  Future<void> _openQuickAdd() => showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const QuickAddSheet(),
  );

  /// Opens what a widget button asked for. A second tap while that sheet is
  /// still open is ignored, so it can't start a second recording.
  Future<void> _openWidgetLink(Uri link) async {
    if (_linkOpen) return;
    _linkOpen = true;
    try {
      switch (link.host) {
        case 'add':
          await _openQuickAdd();
        case 'journal':
          setState(() => _index = 2);
          await openRecordSheet(context, kind: 'journal', autoStart: true);
        case 'weight':
          await _openWeight(link.queryParameters['id'] ?? '');
      }
    } finally {
      _linkOpen = false;
    }
  }

  Future<void> _openWeight(String habitId) async {
    final db = ref.read(databaseProvider);
    final today = formatIsoDate(ref.read(clockProvider)());
    final habit = (await db.getAllHabits())
        .where((h) => h.id == habitId && h.active && h.kind == 'number')
        .firstOrNull;
    final entries = await db.getAllHabitEntries();
    if (habit == null || !mounted) return;
    await toggleOrLogHabit(
      context: context,
      ref: ref,
      habit: habit,
      date: today,
      value:
          entries
              .where((e) => e.habitId == habitId && e.date == today)
              .firstOrNull
              ?.value ??
          '',
      allEntries: entries,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(widgetLinkProvider, (_, link) {
      if (link != null) unawaited(_openWidgetLink(link));
    });
    final voice = ref.watch(voiceNotesProvider).valueOrNull ?? true;
    const titles = ['Today', 'Upcoming', 'Journal', 'Habits', 'Stats'];
    const screens = [
      TodayScreen(),
      UpcomingScreen(),
      JournalScreen(),
      HabitsScreen(),
      StatsScreen(),
    ];

    final scheme = Theme.of(context).colorScheme;
    // A little of the sky's colour behind the title, fading into the page.
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.35],
          colors: [scheme.primaryContainer, scheme.surface],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(titles[_index]),
          actions: [
            IconButton(
              tooltip: 'Someday',
              icon: const Icon(Icons.inbox_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Someday')),
                      body: const SomedayScreen(),
                    ),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Done reminders',
              icon: const Icon(Icons.history),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const DoneScreen()),
                );
              },
            ),
            IconButton(
              tooltip: 'Sync now',
              icon: const Icon(Icons.sync),
              onPressed: () {
                ref.read(syncServiceProvider).syncNow(force: true);
              },
            ),
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Settings')),
                      body: const SettingsScreen(),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: screens[_index],
        floatingActionButton: _index < 3
            ? FloatingActionButton(
                onPressed: _openQuickAdd,
                tooltip: 'Add reminder',
                child: const Icon(Icons.add),
              )
            : null,
        // Five labels share the width; scaled up, "Upcoming" wraps mid-word.
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.0,
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.today_outlined),
                selectedIcon: Icon(Icons.today),
                label: 'Today',
              ),
              const NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: 'Upcoming',
              ),
              NavigationDestination(
                icon: Icon(
                  voice ? Icons.mic_none_outlined : Icons.edit_note_outlined,
                ),
                selectedIcon: Icon(voice ? Icons.mic : Icons.edit_note),
                label: 'Journal',
              ),
              const NavigationDestination(
                icon: Icon(Icons.track_changes_outlined),
                selectedIcon: Icon(Icons.track_changes),
                label: 'Habits',
              ),
              const NavigationDestination(
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart),
                label: 'Stats',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

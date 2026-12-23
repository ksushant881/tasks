import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';
import 'screens/habits_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/lists_screens.dart';
import 'screens/quick_add_sheet.dart';
import 'screens/settings_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/today_screen.dart';

/// Main navigation shell for Tasks (Today, Upcoming, Journal, Habits, Stats).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
  }

  void _openQuickAdd() {
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const QuickAddSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Today', 'Upcoming', 'Journal', 'Habits', 'Stats'];
    const screens = [
      TodayScreen(),
      UpcomingScreen(),
      JournalScreen(),
      HabitsScreen(),
      StatsScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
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
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today),
              label: 'Today',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Upcoming',
            ),
            NavigationDestination(
              icon: Icon(Icons.mic_none_outlined),
              selectedIcon: Icon(Icons.mic),
              label: 'Journal',
            ),
            NavigationDestination(
              icon: Icon(Icons.track_changes_outlined),
              selectedIcon: Icon(Icons.track_changes),
              label: 'Habits',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Stats',
            ),
          ],
        ),
      ),
    );
  }
}

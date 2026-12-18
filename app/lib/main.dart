import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/sample_screen.dart';
import 'ui/theme/app_theme.dart';

void main() {
  runApp(const ProviderScope(child: TasksApp()));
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
      home: const SampleScreen(),
    );
  }
}

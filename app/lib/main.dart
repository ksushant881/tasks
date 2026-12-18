import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/sample_screen.dart';
import 'ui/theme/app_theme.dart';

/// Registers bundled font licences so they appear on the app's licences page.
void registerAppLicenses() {
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/roboto_license.txt',
    );
    yield LicenseEntryWithLineBreaks(['Roboto'], license);
  });
}

void main() {
  registerAppLicenses();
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

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/ui/clock_provider.dart';
import 'package:tasks/ui/theme/app_theme.dart';

bool _fontsLoaded = false;

/// Loads the bundled Roboto font assets so golden tests render real glyphs.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/roboto-regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/roboto-medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/roboto-bold.ttf'));
  await loader.load();
  _fontsLoaded = true;
}

/// Fixed wall-clock time used across all golden screenshots.
final DateTime fixedTestNow = DateTime(2026, 12, 18, 14, 0);

/// Pumps [child] inside a fresh [ProviderScope] and [MaterialApp] with fixed clock,
/// bundled font, and explicit viewport/text scale.
Future<void> pumpGoldenScreen(
  WidgetTester tester, {
  required Widget child,
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  Size size = const Size(360, 640),
  List<ImageProvider> precacheImages = const [],
  List<Override> overrides = const [],
}) async {
  await loadAppFonts();

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => fixedTestNow),
        ...overrides,
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark(),
        home: child,
      ),
    ),
  );

  for (final img in precacheImages) {
    final element = tester.element(find.byType(Scaffold).first);
    await precacheImage(img, element);
  }
  await tester.pumpAndSettle();
}

/// Compares against a golden file only on Windows (Linux CI skips pixel comparison).
Future<void> matchesTasksGolden(
  WidgetTester tester,
  Finder finder,
  String path,
) async {
  if (!Platform.isWindows) {
    return;
  }
  await expectLater(finder, matchesGoldenFile(path));
}

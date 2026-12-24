import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/golden_helper.dart';

/// Loads the bundled fonts once, before any test runs.
///
/// Loading them inside a test makes the engine send a "fonts changed"
/// message; on Linux it can arrive after that test ends and leave a frame
/// callback behind, which fails the test. Here no widget tree exists yet,
/// so waiting for the message first leaves nothing pending.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fontsChanged = Completer<void>();
  void onChange() {
    if (!fontsChanged.isCompleted) fontsChanged.complete();
  }

  PaintingBinding.instance.systemFonts.addListener(onChange);
  await loadAppFonts();
  await fontsChanged.future.timeout(
    const Duration(seconds: 2),
    onTimeout: () {},
  );
  PaintingBinding.instance.systemFonts.removeListener(onChange);
  await testMain();
}

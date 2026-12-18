import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/ui/sample_screen.dart';

import '../helpers/golden_helper.dart';

void main() {
  final variants = [
    ('light_1x', Brightness.light, 1.0),
    ('light_1_3x', Brightness.light, 1.3),
    ('dark_1x', Brightness.dark, 1.0),
    ('dark_1_3x', Brightness.dark, 1.3),
  ];

  for (final (name, brightness, scale) in variants) {
    testWidgets('SampleScreen golden $name', (tester) async {
      await pumpGoldenScreen(
        tester,
        child: const SampleScreen(),
        brightness: brightness,
        textScale: scale,
      );
      await matchesTasksGolden(
        tester,
        find.byType(MaterialApp),
        'goldens/sample_screen_$name.png',
      );
    });
  }
}

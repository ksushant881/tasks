import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tasks/ui/theme/app_theme.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  for (final entry in {
    'light': AppTheme.light().colorScheme,
    'dark': AppTheme.dark().colorScheme,
  }.entries) {
    test('${entry.key} color scheme meets 4.5:1 text contrast', () {
      final s = entry.value;
      final pairs = <(String, Color, Color)>[
        ('onSurface/surface', s.onSurface, s.surface),
        ('onPrimary/primary', s.onPrimary, s.primary),
        (
          'onInverseSurface/inverseSurface',
          s.onInverseSurface,
          s.inverseSurface,
        ),
        (
          'onErrorContainer/errorContainer',
          s.onErrorContainer,
          s.errorContainer,
        ),
      ];
      for (final (name, fg, bg) in pairs) {
        final ratio = _contrastRatio(fg, bg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} $name contrast $ratio < 4.5',
        );
      }
    });
  }
}

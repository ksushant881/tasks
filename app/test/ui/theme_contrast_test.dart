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

/// The fading sky where the date line of Today starts, about 10% down.
Color _dateLine(ColorScheme s) =>
    Color.lerp(s.primaryContainer, s.surface, 0.1 / 0.35)!;

void main() {
  test('the part of the day and its next change', () {
    DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 31, h, m);
    expect(DayPart.at(at(4, 59)), DayPart.night);
    expect(DayPart.at(at(5)), DayPart.morning);
    expect(DayPart.at(at(11)), DayPart.day);
    expect(DayPart.at(at(17)), DayPart.evening);
    expect(DayPart.at(at(20)), DayPart.night);
    expect(DayPart.nextChange(at(0, 30)), at(5));
    expect(DayPart.nextChange(at(5)), at(11));
    expect(DayPart.nextChange(at(19, 59)), at(20));
    expect(DayPart.nextChange(at(20)), DateTime(2027, 1, 1, 5));
  });

  for (final entry in {
    for (final part in DayPart.values) ...{
      'light ${part.name}': AppTheme.light(part).colorScheme,
      'dark ${part.name}': AppTheme.dark(part).colorScheme,
    },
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
        (
          'onPrimaryContainer/primaryContainer',
          s.onPrimaryContainer,
          s.primaryContainer,
        ),
        (
          'onTertiaryContainer/tertiaryContainer',
          s.onTertiaryContainer,
          s.tertiaryContainer,
        ),
        ('onSurfaceVariant/surface', s.onSurfaceVariant, s.surface),
        ('onSurfaceVariant/card', s.onSurfaceVariant, AppTheme.cardColor(s)),
        // The top of the page, behind the title and the date line.
        ('onSurface/sky', s.onSurface, s.primaryContainer),
        ('onSurfaceVariant/sky', s.onSurfaceVariant, _dateLine(s)),
        ('inversePrimary/inverseSurface', s.inversePrimary, s.inverseSurface),
        ('error/card', s.error, AppTheme.cardColor(s)),
        ('tertiary/card', s.tertiary, AppTheme.cardColor(s)),
        ('primary/card', s.primary, AppTheme.cardColor(s)),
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

import 'package:material_ui/material_ui.dart';

/// Material 3 themes for Tasks with a fallback seed color when dynamic color is unavailable.
class AppTheme {
  static const Color _seedColor = Color(0xFF2E6B5E);

  /// Builds the light theme, optionally using a platform-provided [dynamicScheme].
  static ThemeData light({ColorScheme? dynamicScheme}) {
    final scheme =
        dynamicScheme ??
        ColorScheme.fromSeed(
          seedColor: _seedColor,
          brightness: Brightness.light,
        );
    return _buildTheme(scheme);
  }

  /// Builds the dark theme, optionally using a platform-provided [dynamicScheme].
  static ThemeData dark({ColorScheme? dynamicScheme}) {
    final scheme =
        dynamicScheme ??
        ColorScheme.fromSeed(
          seedColor: _seedColor,
          brightness: Brightness.dark,
        );
    return _buildTheme(scheme);
  }

  static ThemeData _buildTheme(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Roboto',
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        floatingLabelBehavior: FloatingLabelBehavior.never,
      ),
    );
  }
}

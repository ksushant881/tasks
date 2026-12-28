import 'package:material_ui/material_ui.dart';

/// Spacing steps used across screens.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

/// Corner radii used across screens.
abstract final class AppRadii {
  static const double control = 12;
  static const double card = 18;
  static const double hero = 24;
  static const double sheet = 28;
}

/// Tasks' own palette: blue-black neutrals with one clear blue, in light and dark.
class AppTheme {
  static const Color brandBlue = Color(0xFF1D5FBF);

  static final ColorScheme lightScheme =
      ColorScheme.fromSeed(
        seedColor: brandBlue,
        brightness: Brightness.light,
      ).copyWith(
        primary: const Color(0xFF1D5FBF),
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFD5E4FA),
        onPrimaryContainer: const Color(0xFF0B2A57),
        secondary: const Color(0xFF4B5565),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFE2E7F0),
        onSecondaryContainer: const Color(0xFF1B2330),
        tertiary: const Color(0xFF8A5A00),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFFBE3B8),
        onTertiaryContainer: const Color(0xFF2A1A00),
        error: const Color(0xFFC4281C),
        onError: const Color(0xFFFFFFFF),
        errorContainer: const Color(0xFFFBDBD7),
        onErrorContainer: const Color(0xFF410E0B),
        surface: const Color(0xFFF4F6FA),
        onSurface: const Color(0xFF111827),
        onSurfaceVariant: const Color(0xFF4B5565),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFFFFFF),
        surfaceContainer: const Color(0xFFEDF0F6),
        surfaceContainerHigh: const Color(0xFFE7EBF3),
        surfaceContainerHighest: const Color(0xFFDFE4EE),
        outline: const Color(0xFF6B7487),
        outlineVariant: const Color(0xFFDCE1EB),
        inverseSurface: const Color(0xFF1F2632),
        onInverseSurface: const Color(0xFFEEF0F5),
        inversePrimary: const Color(0xFF7DB4FF),
        surfaceTint: const Color(0x00000000),
      );

  static final ColorScheme darkScheme =
      ColorScheme.fromSeed(
        seedColor: brandBlue,
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xFF7DB4FF),
        onPrimary: const Color(0xFF06203F),
        primaryContainer: const Color(0xFF223A5C),
        onPrimaryContainer: const Color(0xFFD9E7FD),
        secondary: const Color(0xFFB4BED0),
        onSecondary: const Color(0xFF1B2330),
        secondaryContainer: const Color(0xFF262C38),
        onSecondaryContainer: const Color(0xFFDDE3EE),
        tertiary: const Color(0xFFF0B45A),
        onTertiary: const Color(0xFF2A1A00),
        tertiaryContainer: const Color(0xFF573C08),
        onTertiaryContainer: const Color(0xFFFBE3B8),
        error: const Color(0xFFFF8579),
        onError: const Color(0xFF4F0D07),
        errorContainer: const Color(0xFF6E1F18),
        onErrorContainer: const Color(0xFFFFDAD5),
        surface: const Color(0xFF0F1218),
        onSurface: const Color(0xFFEEF0F5),
        onSurfaceVariant: const Color(0xFFA3A9B8),
        surfaceContainerLowest: const Color(0xFF0B0D12),
        surfaceContainerLow: const Color(0xFF141821),
        surfaceContainer: const Color(0xFF181C25),
        surfaceContainerHigh: const Color(0xFF202632),
        surfaceContainerHighest: const Color(0xFF2A313E),
        outline: const Color(0xFF7A8296),
        outlineVariant: const Color(0xFF262C38),
        inverseSurface: const Color(0xFFEEF0F5),
        onInverseSurface: const Color(0xFF181C25),
        inversePrimary: const Color(0xFF1D5FBF),
        surfaceTint: const Color(0x00000000),
      );

  /// Builds the light theme.
  static ThemeData light() => _buildTheme(lightScheme);

  /// Builds the dark theme.
  static ThemeData dark() => _buildTheme(darkScheme);

  /// Fill colour for cards: white on light, a raised step on dark.
  static Color cardColor(ColorScheme s) => s.brightness == Brightness.light
      ? s.surfaceContainerLowest
      : s.surfaceContainer;

  static ThemeData _buildTheme(ColorScheme scheme) {
    final isLight = scheme.brightness == Brightness.light;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Roboto',
    );
    final text = base.textTheme;
    final cardColor = AppTheme.cardColor(scheme);
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
          fontSize: 22,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: isLight
              ? BorderSide(color: scheme.outlineVariant)
              : BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            fontWeight: FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        highlightElevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: controlShape,
          minimumSize: const Size(64, 44),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: controlShape,
          minimumSize: const Size(64, 44),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: controlShape),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: controlShape,
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: cardColor,
        selectedColor: scheme.primaryContainer,
        labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: BorderSide(color: scheme.outline, width: 2),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight
            ? scheme.surfaceContainerLowest
            : scheme.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.error),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.hero),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        iconColor: scheme.onSurfaceVariant,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: scheme.surfaceContainerHighest,
      ),
    );
  }
}

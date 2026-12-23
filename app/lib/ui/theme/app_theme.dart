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

/// Tasks' own palette: deep green with a warm amber accent, in light and dark.
class AppTheme {
  static const Color brandGreen = Color(0xFF2E6B5E);

  static final ColorScheme lightScheme =
      ColorScheme.fromSeed(
        seedColor: brandGreen,
        brightness: Brightness.light,
      ).copyWith(
        primary: const Color(0xFF1F5C4F),
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFCDEBE1),
        onPrimaryContainer: const Color(0xFF0B2E26),
        secondary: const Color(0xFF4A635B),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFDDE8E3),
        onSecondaryContainer: const Color(0xFF13201C),
        tertiary: const Color(0xFF7A5200),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFFFE2AE),
        onTertiaryContainer: const Color(0xFF281900),
        error: const Color(0xFFB3261E),
        onError: const Color(0xFFFFFFFF),
        errorContainer: const Color(0xFFFCDAD6),
        onErrorContainer: const Color(0xFF410E0B),
        surface: const Color(0xFFF3F6F4),
        onSurface: const Color(0xFF101815),
        onSurfaceVariant: const Color(0xFF55635D),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFFFFFF),
        surfaceContainer: const Color(0xFFEAF0ED),
        surfaceContainerHigh: const Color(0xFFE3EAE6),
        surfaceContainerHighest: const Color(0xFFDCE4E0),
        outline: const Color(0xFF73807A),
        outlineVariant: const Color(0xFFD3DBD7),
        inverseSurface: const Color(0xFF26302C),
        onInverseSurface: const Color(0xFFEDF3F0),
        inversePrimary: const Color(0xFF7FD6B8),
        surfaceTint: const Color(0x00000000),
      );

  static final ColorScheme darkScheme =
      ColorScheme.fromSeed(
        seedColor: brandGreen,
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xFF7FD6B8),
        onPrimary: const Color(0xFF00382B),
        primaryContainer: const Color(0xFF1F5C4F),
        onPrimaryContainer: const Color(0xFFCDEBE1),
        secondary: const Color(0xFFB1CCC2),
        onSecondary: const Color(0xFF1D352E),
        secondaryContainer: const Color(0xFF2A3A35),
        onSecondaryContainer: const Color(0xFFDDE8E3),
        tertiary: const Color(0xFFF4BE55),
        onTertiary: const Color(0xFF281900),
        tertiaryContainer: const Color(0xFF5C3F00),
        onTertiaryContainer: const Color(0xFFFFE2AE),
        error: const Color(0xFFFF9B8A),
        onError: const Color(0xFF5C0F08),
        errorContainer: const Color(0xFF7A1D14),
        onErrorContainer: const Color(0xFFFFDAD4),
        surface: const Color(0xFF0D1311),
        onSurface: const Color(0xFFEDF3F0),
        onSurfaceVariant: const Color(0xFF9DADA6),
        surfaceContainerLowest: const Color(0xFF090E0C),
        surfaceContainerLow: const Color(0xFF131B18),
        surfaceContainer: const Color(0xFF17201D),
        surfaceContainerHigh: const Color(0xFF1E2925),
        surfaceContainerHighest: const Color(0xFF26332E),
        outline: const Color(0xFF6B7A74),
        outlineVariant: const Color(0xFF2A3833),
        inverseSurface: const Color(0xFFEDF3F0),
        onInverseSurface: const Color(0xFF17201D),
        inversePrimary: const Color(0xFF1F5C4F),
        surfaceTint: const Color(0x00000000),
      );

  /// Builds the light theme.
  static ThemeData light() => _buildTheme(lightScheme);

  /// Builds the dark theme.
  static ThemeData dark() => _buildTheme(darkScheme);

  /// Fill colour for cards: white on light, a raised green-black on dark.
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
        floatingLabelBehavior: FloatingLabelBehavior.never,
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

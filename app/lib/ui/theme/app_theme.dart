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

/// Part of the day; the colours follow the sky.
enum DayPart {
  morning(5, 32),
  day(11, null),
  evening(17, 340),
  night(20, 258);

  const DayPart(this.startHour, this.hue);

  final int startHour;

  /// Hue of the neutrals; null keeps the blue ones.
  final double? hue;

  static DayPart at(DateTime now) =>
      values.lastWhere((p) => now.hour >= p.startHour, orElse: () => night);

  /// When the part after the one at [now] starts.
  static DateTime nextChange(DateTime now) {
    for (final p in values) {
      if (now.hour < p.startHour) {
        return DateTime(now.year, now.month, now.day, p.startHour);
      }
    }
    return DateTime(now.year, now.month, now.day + 1, morning.startHour);
  }
}

/// Tasks' own palette in light and dark: near-neutral surfaces with one accent,
/// blue by day, gold in the morning, orange in the evening, violet at night.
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
  static ThemeData light([DayPart part = DayPart.day]) =>
      _buildTheme(_schemeFor(part, lightScheme));

  /// Builds the dark theme.
  static ThemeData dark([DayPart part = DayPart.day]) =>
      _buildTheme(_schemeFor(part, darkScheme));

  /// (part, light): accent, on accent, container, on container.
  static const _accents = {
    (DayPart.morning, true): (
      Color(0xFF7D5700),
      Color(0xFFFFFFFF),
      Color(0xFFFBE4AE),
      Color(0xFF2B1D00),
    ),
    (DayPart.morning, false): (
      Color(0xFFF4C95D),
      Color(0xFF2E2000),
      Color(0xFF5F3F14),
      Color(0xFFFFEBC0),
    ),
    (DayPart.evening, true): (
      Color(0xFFA8431A),
      Color(0xFFFFFFFF),
      Color(0xFFFFDCCB),
      Color(0xFF3A1202),
    ),
    (DayPart.evening, false): (
      Color(0xFFFFA873),
      Color(0xFF3D1604),
      Color(0xFF693721),
      Color(0xFFFFE0D0),
    ),
    (DayPart.night, true): (
      Color(0xFF6046B8),
      Color(0xFFFFFFFF),
      Color(0xFFE4DCFB),
      Color(0xFF1F1147),
    ),
    (DayPart.night, false): (
      Color(0xFFBBA7FF),
      Color(0xFF22124F),
      Color(0xFF3F3370),
      Color(0xFFE9E1FF),
    ),
  };

  static ColorScheme _schemeFor(DayPart part, ColorScheme s) {
    final hue = part.hue;
    if (hue == null) return s;
    Color tint(Color c) => HSLColor.fromColor(c).withHue(hue).toColor();
    final isLight = s.brightness == Brightness.light;
    final (accent, onAccent, container, onContainer) =
        _accents[(part, isLight)]!;
    return s.copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: container,
      onPrimaryContainer: onContainer,
      // The usual "slow" gold would look like the morning accent.
      tertiary: part == DayPart.morning
          ? Color(isLight ? 0xFFB04A12 : 0xFFFF9E66)
          : null,
      secondary: tint(s.secondary),
      onSecondary: tint(s.onSecondary),
      secondaryContainer: tint(s.secondaryContainer),
      onSecondaryContainer: tint(s.onSecondaryContainer),
      surface: tint(s.surface),
      onSurface: tint(s.onSurface),
      onSurfaceVariant: tint(s.onSurfaceVariant),
      surfaceContainerLowest: tint(s.surfaceContainerLowest),
      surfaceContainerLow: tint(s.surfaceContainerLow),
      surfaceContainer: tint(s.surfaceContainer),
      surfaceContainerHigh: tint(s.surfaceContainerHigh),
      surfaceContainerHighest: tint(s.surfaceContainerHighest),
      outline: tint(s.outline),
      outlineVariant: tint(s.outlineVariant),
      inverseSurface: tint(s.inverseSurface),
      onInverseSurface: tint(s.onInverseSurface),
      inversePrimary: _accents[(part, !isLight)]!.$1,
    );
  }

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

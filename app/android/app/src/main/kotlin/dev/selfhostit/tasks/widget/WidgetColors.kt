package dev.selfhostit.tasks.widget

import androidx.compose.ui.graphics.Color
import androidx.glance.color.ColorProvider
import androidx.glance.color.ColorProviders
import androidx.glance.color.colorProviders

/** The app's own palette (lib/ui/theme/app_theme.dart), day and night, for the widget. */
object WidgetColors {
    private fun c(day: Long, night: Long) = ColorProvider(day = Color(day), night = Color(night))

    val colors: ColorProviders = colorProviders(
        primary = c(0xFF1D5FBF, 0xFF7DB4FF),
        onPrimary = c(0xFFFFFFFF, 0xFF06203F),
        primaryContainer = c(0xFFD5E4FA, 0xFF223A5C),
        onPrimaryContainer = c(0xFF0B2A57, 0xFFD9E7FD),
        secondary = c(0xFF4B5565, 0xFFB4BED0),
        onSecondary = c(0xFFFFFFFF, 0xFF1B2330),
        secondaryContainer = c(0xFFE2E7F0, 0xFF262C38),
        onSecondaryContainer = c(0xFF1B2330, 0xFFDDE3EE),
        tertiary = c(0xFF8A5A00, 0xFFF0B45A),
        onTertiary = c(0xFFFFFFFF, 0xFF2A1A00),
        tertiaryContainer = c(0xFFFBE3B8, 0xFF573C08),
        onTertiaryContainer = c(0xFF2A1A00, 0xFFFBE3B8),
        error = c(0xFFC4281C, 0xFFFF8579),
        errorContainer = c(0xFFFBDBD7, 0xFF6E1F18),
        onError = c(0xFFFFFFFF, 0xFF4F0D07),
        onErrorContainer = c(0xFF410E0B, 0xFFFFDAD5),
        background = c(0xFFF4F6FA, 0xFF0F1218),
        onBackground = c(0xFF111827, 0xFFEEF0F5),
        surface = c(0xFFFFFFFF, 0xFF181C25),
        onSurface = c(0xFF111827, 0xFFEEF0F5),
        surfaceVariant = c(0xFFE7EBF3, 0xFF2A313E),
        onSurfaceVariant = c(0xFF4B5565, 0xFFA3A9B8),
        outline = c(0xFF6B7487, 0xFF7A8296),
        inverseOnSurface = c(0xFFEEF0F5, 0xFF181C25),
        inverseSurface = c(0xFF1F2632, 0xFFEEF0F5),
        inversePrimary = c(0xFF7DB4FF, 0xFF1D5FBF),
        widgetBackground = c(0xFFFFFFFF, 0xFF181C25),
    )
}

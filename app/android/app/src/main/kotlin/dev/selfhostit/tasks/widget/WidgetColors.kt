package dev.selfhostit.tasks.widget

import androidx.compose.ui.graphics.Color
import androidx.glance.color.ColorProvider
import androidx.glance.color.ColorProviders
import androidx.glance.color.colorProviders

/** The app's own palette (lib/ui/theme/app_theme.dart), day and night, for the widget. */
object WidgetColors {
    private fun c(day: Long, night: Long) = ColorProvider(day = Color(day), night = Color(night))

    val colors: ColorProviders = colorProviders(
        primary = c(0xFF1F5C4F, 0xFF7FD6B8),
        onPrimary = c(0xFFFFFFFF, 0xFF00382B),
        primaryContainer = c(0xFFCDEBE1, 0xFF1F5C4F),
        onPrimaryContainer = c(0xFF0B2E26, 0xFFCDEBE1),
        secondary = c(0xFF4A635B, 0xFFB1CCC2),
        onSecondary = c(0xFFFFFFFF, 0xFF1D352E),
        secondaryContainer = c(0xFFDDE8E3, 0xFF2A3A35),
        onSecondaryContainer = c(0xFF13201C, 0xFFDDE8E3),
        tertiary = c(0xFF7A5200, 0xFFF4BE55),
        onTertiary = c(0xFFFFFFFF, 0xFF281900),
        tertiaryContainer = c(0xFFFFE2AE, 0xFF5C3F00),
        onTertiaryContainer = c(0xFF281900, 0xFFFFE2AE),
        error = c(0xFFB3261E, 0xFFFF9B8A),
        errorContainer = c(0xFFFCDAD6, 0xFF7A1D14),
        onError = c(0xFFFFFFFF, 0xFF5C0F08),
        onErrorContainer = c(0xFF410E0B, 0xFFFFDAD4),
        background = c(0xFFF3F6F4, 0xFF0D1311),
        onBackground = c(0xFF101815, 0xFFEDF3F0),
        surface = c(0xFFFFFFFF, 0xFF17201D),
        onSurface = c(0xFF101815, 0xFFEDF3F0),
        surfaceVariant = c(0xFFE3EAE6, 0xFF26332E),
        onSurfaceVariant = c(0xFF55635D, 0xFF9DADA6),
        outline = c(0xFF73807A, 0xFF6B7A74),
        inverseOnSurface = c(0xFFEDF3F0, 0xFF17201D),
        inverseSurface = c(0xFF26302C, 0xFFEDF3F0),
        inversePrimary = c(0xFF7FD6B8, 0xFF1F5C4F),
        widgetBackground = c(0xFFFFFFFF, 0xFF17201D),
    )
}

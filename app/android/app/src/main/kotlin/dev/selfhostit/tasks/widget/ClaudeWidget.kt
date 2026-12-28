package dev.selfhostit.tasks.widget

import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import dev.selfhostit.tasks.MainActivity
import HomeWidgetGlanceState
import HomeWidgetGlanceStateDefinition
import org.json.JSONObject

/** One limit, with texts made by `ClaudeUsage.widgetJson` in Dart. */
private data class ClaudeLimitState(
    val name: String,
    val left: Int,
    val pace: String,
    val reset: String,
    val hint: String,
)

/** What is left of the 5-hour and weekly Claude limits; a tap opens the app. */
class ClaudeWidget : GlanceAppWidget() {

    companion object {
        private val TEXT_ONLY = DpSize(110.dp, 48.dp)
        private val STACKED = DpSize(110.dp, 100.dp)
        private val WIDE = DpSize(250.dp, 48.dp)
        private val WIDE_TALL = DpSize(250.dp, 100.dp)
    }

    override val sizeMode = SizeMode.Responsive(
        setOf(TEXT_ONLY, STACKED, WIDE, WIDE_TALL),
    )

    override val stateDefinition = HomeWidgetGlanceStateDefinition()

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val raw = currentState<HomeWidgetGlanceState>().preferences
                .getString("claude_snapshot", null)
            GlanceTheme(colors = WidgetColors.colors) {
                Content(context, raw?.let(::JSONObject))
            }
        }
    }

    @Composable
    private fun Content(context: Context, state: JSONObject?) {
        val size = LocalSize.current
        val modifier = GlanceModifier
            .fillMaxSize()
            .background(GlanceTheme.colors.surface)
            .let {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    it.cornerRadius(android.R.dimen.system_app_widget_background_radius)
                } else {
                    it.cornerRadius(16.dp)
                }
            }
            .padding(horizontal = 14.dp, vertical = 6.dp)
            .clickable(actionStartActivity(Intent(context, MainActivity::class.java)))

        val limitsJson = state?.optJSONArray("limits")
        val limits = (0 until (limitsJson?.length() ?: 0)).map {
            val o = limitsJson!!.getJSONObject(it)
            ClaudeLimitState(
                name = o.getString("name"),
                left = o.getInt("left"),
                pace = if (o.isNull("pace")) "" else o.getString("pace"),
                reset = o.getString("reset"),
                hint = if (o.isNull("hint")) "" else o.getString("hint"),
            )
        }

        Column(modifier = modifier, verticalAlignment = Alignment.CenterVertically) {
            when {
                limits.isEmpty() -> Label("No Claude limits yet", strong = true)
                size.width >= WIDE.width -> {
                    val tall = size.height >= WIDE_TALL.height
                    Row(modifier = GlanceModifier.fillMaxWidth()) {
                        limits.forEachIndexed { i, limit ->
                            if (i > 0) Spacer(GlanceModifier.width(16.dp))
                            Column(modifier = GlanceModifier.defaultWeight()) {
                                Limit(limit)
                                Label(limit.reset)
                                if (tall && limit.hint.isNotEmpty()) Label(limit.hint)
                            }
                        }
                    }
                    if (tall) {
                        Spacer(GlanceModifier.height(6.dp))
                        Label(state!!.getString("footer"))
                    }
                }
                size.height >= STACKED.height -> limits.forEachIndexed { i, limit ->
                    if (i > 0) Spacer(GlanceModifier.height(8.dp))
                    // Glance drops everything after 10 children of one column.
                    Column {
                        Limit(limit)
                        Label(limit.reset)
                    }
                }
                else -> limits.forEach { Label("${it.name}: ${it.left}% left", strong = true) }
            }
        }
    }

    @Composable
    private fun Limit(limit: ClaudeLimitState) {
        Label("${limit.name}: ${limit.left}% left", strong = true)
        Spacer(GlanceModifier.height(3.dp))
        LinearProgressIndicator(
            progress = limit.left / 100f,
            modifier = GlanceModifier.fillMaxWidth().height(6.dp),
            // Same meaning as on Today: too slow, too fast, or fine.
            color = when (limit.pace) {
                "slow" -> GlanceTheme.colors.tertiary
                "fast" -> GlanceTheme.colors.error
                else -> GlanceTheme.colors.primary
            },
            backgroundColor = GlanceTheme.colors.surfaceVariant,
        )
        Spacer(GlanceModifier.height(2.dp))
    }

    @Composable
    private fun Label(text: String, strong: Boolean = false) {
        Text(
            text = text,
            style = TextStyle(
                color = if (strong) {
                    GlanceTheme.colors.onSurface
                } else {
                    GlanceTheme.colors.onSurfaceVariant
                },
                fontSize = if (strong) 14.sp else 11.sp,
                fontWeight = if (strong) FontWeight.Bold else FontWeight.Normal,
            ),
            maxLines = 1,
        )
    }
}

class ClaudeWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ClaudeWidget()
}

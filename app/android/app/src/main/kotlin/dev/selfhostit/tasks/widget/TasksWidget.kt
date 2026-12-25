package dev.selfhostit.tasks.widget

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Build
import androidx.core.graphics.ColorUtils
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import dev.selfhostit.tasks.MainActivity
import dev.selfhostit.tasks.R
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import HomeWidgetGlanceState
import HomeWidgetGlanceStateDefinition
import org.json.JSONObject

data class WidgetHabit(
    val id: String,
    val name: String,
    val shortLabel: String,
    val caption: String,
    val kind: String,
    val done: Boolean,
    val skipped: Boolean,
    val displayValue: String,
)

data class WidgetReminder(
    val id: String,
    val title: String,
    val badge: String,
    val overdue: Boolean,
)

data class WidgetState(
    val configured: Boolean,
    val dateLabel: String,
    val habitsDone: Int,
    val habitsTotal: Int,
    val allHabitsDone: Boolean,
    val summaryLabel: String,
    val staleLabel: String?,
    val habits: List<WidgetHabit>,
    val reminders: List<WidgetReminder>,
    val showWakeButton: Boolean = false,
    val voiceNotes: Boolean = true,
    val wakeHabitId: String? = null,
) {
    companion object {
        fun fromJson(raw: String?): WidgetState {
            if (raw.isNullOrBlank()) {
                return WidgetState(
                    configured = false,
                    dateLabel = "Today",
                    habitsDone = 0,
                    habitsTotal = 0,
                    allHabitsDone = false,
                    summaryLabel = "Open Tasks to connect",
                    staleLabel = null,
                    habits = emptyList(),
                    reminders = emptyList(),
                    showWakeButton = false,
                    wakeHabitId = null,
                )
            }
            val obj = JSONObject(raw)
            val habitsArr = obj.optJSONArray("habits")
            val habits = mutableListOf<WidgetHabit>()
            if (habitsArr != null) {
                for (i in 0 until habitsArr.length()) {
                    val h = habitsArr.getJSONObject(i)
                    habits.add(
                        WidgetHabit(
                            id = h.getString("id"),
                            name = h.getString("name"),
                            shortLabel = h.optString("short", "?"),
                            caption = h.optString("caption", ""),
                            kind = h.optString("kind", "check"),
                            done = h.optBoolean("done", false),
                            skipped = h.optBoolean("skipped", false),
                            displayValue = h.optString("display_value", "?"),
                        ),
                    )
                }
            }
            val remsArr = obj.optJSONArray("reminders")
            val reminders = mutableListOf<WidgetReminder>()
            if (remsArr != null) {
                for (i in 0 until remsArr.length()) {
                    val r = remsArr.getJSONObject(i)
                    reminders.add(
                        WidgetReminder(
                            id = r.getString("id"),
                            title = r.getString("title"),
                            badge = r.optString("badge", "Today"),
                            overdue = r.optBoolean("overdue", false),
                        ),
                    )
                }
            }
            val staleLabel = if (obj.isNull("stale_label")) {
                null
            } else {
                obj.optString("stale_label", "").ifBlank { null }
            }
            return WidgetState(
                configured = obj.optBoolean("configured", false),
                dateLabel = obj.optString("date_label", "Today"),
                habitsDone = obj.optInt("habits_done", 0),
                habitsTotal = obj.optInt("habits_total", 0),
                allHabitsDone = obj.optBoolean("all_habits_done", false),
                summaryLabel = obj.optString("summary_label", "0 left"),
                staleLabel = staleLabel,
                habits = habits,
                reminders = reminders,
                showWakeButton = obj.optBoolean("show_wake_button", false),
                voiceNotes = obj.optBoolean("voice_notes", true),
                wakeHabitId = obj.optString("wake_habit_id", "").ifBlank { null },
            )
        }
    }
}

class TasksWidget : GlanceAppWidget() {

    companion object {
        private val SMALL = DpSize(110.dp, 100.dp)
        private val COMPACT_4X1 = DpSize(250.dp, 48.dp)
        private val MEDIUM_4X2 = DpSize(250.dp, 100.dp)
        private val LARGE_4X3 = DpSize(250.dp, 200.dp)
        private val XLARGE_4X4 = DpSize(250.dp, 300.dp)
    }

    override val sizeMode = SizeMode.Responsive(
        setOf(SMALL, COMPACT_4X1, MEDIUM_4X2, LARGE_4X3, XLARGE_4X4),
    )

    // The snapshot is read through Glance state, inside composition, so an
    // update() reaches a widget whose session is still running (for example
    // right after one of its own checkboxes was tapped).
    override val stateDefinition = HomeWidgetGlanceStateDefinition()

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val prefs = currentState<HomeWidgetGlanceState>().preferences
            val state = WidgetState.fromJson(prefs.getString("tasks_snapshot", null))
            GlanceTheme(colors = WidgetColors.colors) {
                WidgetContent(context = context, state = state)
            }
        }
    }

    @Composable
    private fun WidgetContent(context: Context, state: WidgetState) {
        val size = LocalSize.current
        val bgModifier = GlanceModifier
            .fillMaxSize()
            .background(GlanceTheme.colors.surface)
            .let {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    it.cornerRadius(android.R.dimen.system_app_widget_background_radius)
                } else {
                    it.cornerRadius(16.dp)
                }
            }
            .padding(12.dp)

        if (!state.configured && state.reminders.isEmpty() && state.habits.isEmpty()) {
            Box(
                modifier = bgModifier.clickable(
                    actionStartActivity(Intent(context, MainActivity::class.java)),
                ),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = "Open Tasks to connect",
                    style = TextStyle(
                        color = GlanceTheme.colors.onSurface,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                )
            }
            return
        }

        if (size.width < 200.dp) {
            SmallLayout(context, state, bgModifier)
        } else if (size.height < 95.dp) {
            Compact4x1Layout(context, state, bgModifier)
        } else if (size.height < 195.dp) {
            MediumLayout(context, state, bgModifier, showOneReminder = size.height >= 155.dp)
        } else {
            LargeLayout(context, state, bgModifier)
        }
    }

    @Composable
    private fun Compact4x1Layout(
        context: Context,
        state: WidgetState,
        modifier: GlanceModifier,
    ) {
        Box(modifier = modifier, contentAlignment = Alignment.Center) {
            HeaderRow(context, state, ringSizeDp = 36)
        }
    }

    @Composable
    private fun SmallLayout(
        context: Context,
        state: WidgetState,
        modifier: GlanceModifier,
    ) {
        Column(
            modifier = modifier.clickable(
                actionStartActivity(Intent(context, MainActivity::class.java)),
            ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            ProgressRing(
                context = context,
                done = state.habitsDone,
                total = state.habitsTotal,
                sizeDp = 48,
                fontSizeSp = 13,
            )
            Spacer(modifier = GlanceModifier.height(8.dp))
            Text(
                text = "${state.habitsDone}/${state.habitsTotal} habits",
                style = TextStyle(
                    color = GlanceTheme.colors.onSurface,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
            Text(
                text = state.summaryLabel,
                style = TextStyle(
                    color = GlanceTheme.colors.onSurfaceVariant,
                    fontSize = 12.sp,
                ),
            )
            if (state.staleLabel != null) {
                Spacer(modifier = GlanceModifier.height(2.dp))
                Text(
                    text = state.staleLabel,
                    style = TextStyle(
                        color = GlanceTheme.colors.onSurfaceVariant,
                        fontSize = 10.sp,
                    ),
                )
            }
        }
    }

    @Composable
    private fun MediumLayout(
        context: Context,
        state: WidgetState,
        modifier: GlanceModifier,
        showOneReminder: Boolean,
    ) {
        Column(modifier = modifier) {
            HeaderRow(context, state, ringSizeDp = 40)
            Spacer(modifier = GlanceModifier.height(4.dp))
            HabitRow(context, state, showLabels = false)
            if (showOneReminder) {
                Spacer(modifier = GlanceModifier.height(4.dp))
                if (state.reminders.isEmpty()) {
                    Text(
                        text = "Nothing due today",
                        style = TextStyle(
                            color = GlanceTheme.colors.onSurfaceVariant,
                            fontSize = 13.sp,
                        ),
                    )
                } else {
                    ReminderRow(context, state.reminders.first())
                    if (state.reminders.size > 1) {
                        Text(
                            text = "+${state.reminders.size - 1} more",
                            style = TextStyle(
                                color = GlanceTheme.colors.primary,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                            ),
                        )
                    }
                }
            }
            if (state.staleLabel != null && showOneReminder) {
                Spacer(modifier = GlanceModifier.height(2.dp))
                Text(
                    text = state.staleLabel,
                    style = TextStyle(
                        color = GlanceTheme.colors.onSurfaceVariant,
                        fontSize = 10.sp,
                    ),
                )
            }
        }
    }

    @Composable
    private fun LargeLayout(
        context: Context,
        state: WidgetState,
        modifier: GlanceModifier,
    ) {
        Column(modifier = modifier) {
            HeaderRow(context, state, showMic = state.voiceNotes)
            Spacer(modifier = GlanceModifier.height(8.dp))
            HabitRow(context, state, showLabels = true)
            Spacer(modifier = GlanceModifier.height(8.dp))
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(GlanceTheme.colors.surfaceVariant),
            ) {}
            Spacer(modifier = GlanceModifier.height(8.dp))
            if (state.reminders.isEmpty()) {
                Box(
                    modifier = GlanceModifier.fillMaxSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = "Nothing due today",
                        style = TextStyle(
                            color = GlanceTheme.colors.onSurfaceVariant,
                            fontSize = 14.sp,
                        ),
                    )
                }
            } else {
                LazyColumn(modifier = GlanceModifier.defaultWeight()) {
                    items(state.reminders, itemId = { it.id.hashCode().toLong() }) { rem ->
                        ReminderRow(context, rem)
                    }
                }
            }
            if (state.staleLabel != null) {
                Spacer(modifier = GlanceModifier.height(4.dp))
                Text(
                    text = state.staleLabel,
                    style = TextStyle(
                        color = GlanceTheme.colors.onSurfaceVariant,
                        fontSize = 11.sp,
                    ),
                )
            }
        }
    }

    @Composable
    private fun HeaderRow(
        context: Context,
        state: WidgetState,
        ringSizeDp: Int = 42,
        showMic: Boolean = false,
    ) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = GlanceModifier
                    .clickable(
                        actionStartActivity(Intent(context, MainActivity::class.java)),
                    ),
            ) {
                ProgressRing(
                    context = context,
                    done = state.habitsDone,
                    total = state.habitsTotal,
                    sizeDp = ringSizeDp,
                    fontSizeSp = if (ringSizeDp < 40) 11 else 12,
                )
            }
            Spacer(modifier = GlanceModifier.width(8.dp))
            Column(
                modifier = GlanceModifier.defaultWeight(),
            ) {
                if (state.showWakeButton && state.wakeHabitId != null) {
                    Box(
                        modifier = GlanceModifier
                            .background(GlanceTheme.colors.primary)
                            .cornerRadius(16.dp)
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                            .semantics { contentDescription = "I'm up" }
                            .clickable(
                                actionRunCallback<ToggleHabitCallback>(
                                    androidx.glance.action.actionParametersOf(
                                        ToggleHabitCallback.HABIT_ID to state.wakeHabitId,
                                    ),
                                ),
                            ),
                    ) {
                        Text(
                            text = "I'm up",
                            style = TextStyle(
                                color = GlanceTheme.colors.onPrimary,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                            ),
                            maxLines = 1,
                        )
                    }
                } else {
                    Text(
                        text = state.dateLabel,
                        style = TextStyle(
                            color = GlanceTheme.colors.onSurface,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                        maxLines = 1,
                        modifier = GlanceModifier.clickable(
                            actionStartActivity(Intent(context, MainActivity::class.java)),
                        ),
                    )
                }
                Text(
                    text = state.summaryLabel,
                    style = TextStyle(
                        color = GlanceTheme.colors.onSurfaceVariant,
                        fontSize = 12.sp,
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier.clickable(
                        actionStartActivity(Intent(context, MainActivity::class.java)),
                    ),
                )
            }
            if (showMic) {
                Box(
                    modifier = GlanceModifier
                        .size(48.dp)
                        .background(GlanceTheme.colors.secondaryContainer)
                        .cornerRadius(24.dp)
                        .semantics { contentDescription = "Record voice journal" }
                        .clickable(
                            actionStartActivity(
                                Intent(context, MainActivity::class.java).apply {
                                    data = android.net.Uri.parse("tasks://journal/record")
                                },
                            ),
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    Image(
                        provider = ImageProvider(R.drawable.ic_widget_mic),
                        contentDescription = null,
                        modifier = GlanceModifier.size(24.dp),
                        colorFilter = ColorFilter.tint(GlanceTheme.colors.onSecondaryContainer),
                    )
                }
                Spacer(modifier = GlanceModifier.width(6.dp))
            }
            Box(
                modifier = GlanceModifier
                    .size(48.dp)
                    .background(GlanceTheme.colors.primary)
                    .cornerRadius(24.dp)
                    .semantics { contentDescription = "Quick add reminder" }
                    .clickable(
                        actionStartActivity(Intent(context, QuickAddActivity::class.java)),
                    ),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = "+",
                    style = TextStyle(
                        color = GlanceTheme.colors.onPrimary,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
        }
    }

    @Composable
    private fun HabitRow(
        context: Context,
        state: WidgetState,
        showLabels: Boolean = true,
    ) {
        if (state.habits.isEmpty()) return
        if (state.allHabitsDone) {
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .background(GlanceTheme.colors.secondaryContainer)
                    .cornerRadius(12.dp)
                    .padding(horizontal = 12.dp, vertical = 8.dp),
            ) {
                Text(
                    text = "✓ All habits done",
                    style = TextStyle(
                        color = GlanceTheme.colors.onSecondaryContainer,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                )
            }
            return
        }

        Row(modifier = GlanceModifier.fillMaxWidth()) {
            for (h in state.habits.take(7)) {
                val clickAction = if (h.kind == "number") {
                    actionStartActivity(
                        Intent(context, WeightEntryActivity::class.java).apply {
                            putExtra("habit_id", h.id)
                            putExtra("habit_name", h.name)
                            putExtra("initial_value", h.displayValue)
                        },
                    )
                } else {
                    actionRunCallback<ToggleHabitCallback>(
                        androidx.glance.action.actionParametersOf(
                            ToggleHabitCallback.HABIT_ID to h.id,
                        ),
                    )
                }

                Column(
                    modifier = GlanceModifier
                        .defaultWeight()
                        .semantics { contentDescription = "Toggle ${h.name}" }
                        .clickable(clickAction),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    if (h.done) {
                        Box(
                            modifier = GlanceModifier
                                .size(40.dp)
                                .background(GlanceTheme.colors.primary)
                                .cornerRadius(20.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = h.displayValue,
                                style = TextStyle(
                                    color = GlanceTheme.colors.onPrimary,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                ),
                                maxLines = 1,
                            )
                        }
                    } else if (h.skipped) {
                        Box(
                            modifier = GlanceModifier
                                .size(40.dp)
                                .cornerRadius(20.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = "–",
                                style = TextStyle(
                                    color = GlanceTheme.colors.onSurfaceVariant,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium,
                                ),
                                maxLines = 1,
                            )
                        }
                    } else {
                        Box(
                            modifier = GlanceModifier
                                .size(40.dp)
                                .background(GlanceTheme.colors.outline)
                                .cornerRadius(20.dp)
                                .padding(1.5.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Box(
                                modifier = GlanceModifier
                                    .fillMaxSize()
                                    .background(GlanceTheme.colors.surface)
                                    .cornerRadius(18.5.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = h.displayValue,
                                    style = TextStyle(
                                        color = GlanceTheme.colors.onSurface,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold,
                                    ),
                                    maxLines = 1,
                                )
                            }
                        }
                    }
                    if (showLabels) {
                        // A blank caption keeps the row height without
                        // repeating the circle text.
                        Text(
                            text = h.caption.ifEmpty { " " },
                            style = TextStyle(
                                color = GlanceTheme.colors.onSurfaceVariant,
                                fontSize = 11.sp,
                            ),
                            maxLines = 1,
                        )
                    }
                }
            }
        }
    }

    @Composable
    private fun ReminderRow(context: Context, rem: WidgetReminder) {
        Row(
            modifier = GlanceModifier
                .fillMaxWidth()
                .height(48.dp)
                .padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = GlanceModifier
                    .size(48.dp)
                    .semantics { contentDescription = "Mark ${rem.title} done" }
                    .clickable(
                        actionRunCallback<CompleteReminderCallback>(
                            androidx.glance.action.actionParametersOf(
                                CompleteReminderCallback.REMINDER_ID to rem.id,
                            ),
                        ),
                    ),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = "☐",
                    style = TextStyle(
                        color = GlanceTheme.colors.primary,
                        fontSize = 18.sp,
                    ),
                )
            }
            Text(
                text = rem.title,
                modifier = GlanceModifier
                    .defaultWeight()
                    .clickable(
                        actionStartActivity(Intent(context, MainActivity::class.java)),
                    ),
                style = TextStyle(
                    color = GlanceTheme.colors.onSurface,
                    fontSize = 14.sp,
                ),
                maxLines = 1,
            )
            Spacer(modifier = GlanceModifier.width(6.dp))
            Box(
                modifier = GlanceModifier
                    .background(
                        if (rem.overdue) {
                            GlanceTheme.colors.errorContainer
                        } else {
                            GlanceTheme.colors.surfaceVariant
                        },
                    )
                    .cornerRadius(8.dp)
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            ) {
                Text(
                    text = rem.badge,
                    style = TextStyle(
                        color = if (rem.overdue) {
                            GlanceTheme.colors.onErrorContainer
                        } else {
                            GlanceTheme.colors.onSurfaceVariant
                        },
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                    maxLines = 1,
                )
            }
        }
    }

    @Composable
    private fun ProgressRing(
        context: Context,
        done: Int,
        total: Int,
        sizeDp: Int,
        fontSizeSp: Int,
    ) {
        val density = context.resources.displayMetrics.density
        val sizePx = (sizeDp * density).toInt().coerceAtLeast(48)
        val strokePx = 4f * density
        val bgColor = GlanceTheme.colors.surface.getColor(context).toArgb()
        val trackColor = GlanceTheme.colors.surfaceVariant.getColor(context).toArgb()
        val rawArc = GlanceTheme.colors.primary.getColor(context).toArgb()
        val arcColor = if (ColorUtils.calculateContrast(rawArc, bgColor) >= 3.0) {
            rawArc
        } else {
            GlanceTheme.colors.onSurface.getColor(context).toArgb()
        }
        val bitmap = drawProgressRingBitmap(done, total, sizePx, strokePx, trackColor, arcColor)

        Box(
            modifier = GlanceModifier
                .size(sizeDp.dp)
                .semantics { contentDescription = "$done of $total habits done" },
            contentAlignment = Alignment.Center,
        ) {
            Image(
                provider = ImageProvider(bitmap),
                contentDescription = "$done of $total habits done",
                modifier = GlanceModifier.fillMaxSize(),
            )
            Text(
                text = "$done/$total",
                style = TextStyle(
                    color = GlanceTheme.colors.onSurface,
                    fontSize = fontSizeSp.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
        }
    }

    private fun drawProgressRingBitmap(
        done: Int,
        total: Int,
        sizePx: Int,
        strokePx: Float,
        trackColor: Int,
        arcColor: Int,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val inset = strokePx / 2f + 2f
        val rect = RectF(inset, inset, sizePx - inset, sizePx - inset)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = strokePx
            color = trackColor
        }
        canvas.drawArc(rect, 0f, 360f, false, trackPaint)

        if (total > 0 && done > 0) {
            val sweep = (done.toFloat() / total.toFloat()).coerceIn(0f, 1f) * 360f
            val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = strokePx
                strokeCap = Paint.Cap.ROUND
                color = arcColor
            }
            canvas.drawArc(rect, -90f, sweep, false, arcPaint)
        }
        return bitmap
    }
}

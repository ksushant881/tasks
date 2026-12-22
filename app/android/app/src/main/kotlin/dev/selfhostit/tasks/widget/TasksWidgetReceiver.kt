package dev.selfhostit.tasks.widget

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.glance.GlanceId
import androidx.glance.action.ActionParameters
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.action.ActionCallback
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

class TasksWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TasksWidget()

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action
        if (action == Intent.ACTION_DATE_CHANGED || action == Intent.ACTION_TIMEZONE_CHANGED) {
            MainScope().launch {
                val manager = GlanceAppWidgetManager(context)
                val ids = manager.getGlanceIds(TasksWidget::class.java)
                for (id in ids) {
                    glanceAppWidget.update(context, id)
                }
            }
        }
    }
}

class CompleteReminderCallback : ActionCallback {
    companion object {
        val REMINDER_ID = ActionParameters.Key<String>("reminder_id")
    }

    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters,
    ) {
        val id = parameters[REMINDER_ID] ?: return
        android.util.Log.i("TasksWidget", "CompleteReminderCallback id=$id")
        val uri = Uri.parse("tasks://complete?id=${Uri.encode(id)}")
        HomeWidgetBackgroundIntent.getBroadcast(context, uri).send()
    }
}

class ToggleHabitCallback : ActionCallback {
    companion object {
        val HABIT_ID = ActionParameters.Key<String>("habit_id")
    }

    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters,
    ) {
        val id = parameters[HABIT_ID] ?: return
        android.util.Log.i("TasksWidget", "ToggleHabitCallback id=$id")
        val uri = Uri.parse("tasks://habit?id=${Uri.encode(id)}")
        HomeWidgetBackgroundIntent.getBroadcast(context, uri).send()
    }
}

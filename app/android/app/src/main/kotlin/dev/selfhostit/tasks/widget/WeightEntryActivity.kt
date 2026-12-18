package dev.selfhostit.tasks.widget

import android.content.Context
import android.os.Bundle
import es.antonborri.home_widget.HomeWidgetPlugin
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

class WeightEntryActivity : FlutterActivity() {
    companion object {
        private const val ENGINE_ID = "tasks_weight_engine"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val prefs = HomeWidgetPlugin.getData(this)
        prefs.edit()
            .putString("overlay_habit_id", intent.getStringExtra("habit_id") ?: "weight-kg")
            .putString("overlay_habit_name", intent.getStringExtra("habit_name") ?: "Weight (kg)")
            .putString("overlay_initial_value", intent.getStringExtra("initial_value") ?: "70.0")
            .apply()
        super.onCreate(savedInstanceState)
    }

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode {
        return FlutterActivityLaunchConfigs.BackgroundMode.transparent
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        val existing = cache.get(ENGINE_ID)
        if (existing != null) {
            return existing
        }
        val engine = FlutterEngine(context.applicationContext)
        val bundlePath = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(bundlePath, "weightMain"),
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false
}

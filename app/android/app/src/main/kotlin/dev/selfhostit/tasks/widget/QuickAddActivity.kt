package dev.selfhostit.tasks.widget

import android.content.Context
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

class QuickAddActivity : FlutterActivity() {
    private var createMs: Long = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        createMs = SystemClock.elapsedRealtime()
        Log.i("TasksTiming", "QuickAddActivity.onCreate t=$createMs")
        super.onCreate(savedInstanceState)
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        val nowMs = SystemClock.elapsedRealtime()
        Log.i("TasksTiming", "QuickAddActivity.firstFrame delta=${nowMs - createMs}ms")
    }

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode {
        return FlutterActivityLaunchConfigs.BackgroundMode.transparent
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val engine = FlutterEngine(context.applicationContext)
        val bundlePath = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(bundlePath, "quickAddMain"),
        )
        return engine
    }

    override fun shouldDestroyEngineWithHost(): Boolean = true
}

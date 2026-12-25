package dev.selfhostit.tasks.widget

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import dev.selfhostit.tasks.MainActivity

/**
 * Opens the app on the voice recorder. Not exported, so no other app can start a recording;
 * Flutter ignores links in intents to the exported [MainActivity] in release builds.
 */
class RecordVoiceActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MainActivity.pendingLink = "tasks://journal/record"
        startActivity(
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        finish()
    }
}

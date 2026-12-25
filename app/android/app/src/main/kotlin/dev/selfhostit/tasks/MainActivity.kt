package dev.selfhostit.tasks

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun getInitialRoute(): String? = takeLink() ?: super.getInitialRoute()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeLink()?.let { flutterEngine?.navigationChannel?.pushRouteInformation(it) }
    }

    companion object {
        /** Set by a private widget activity right before it opens this one. */
        var pendingLink: String? = null

        private fun takeLink(): String? = pendingLink.also { pendingLink = null }
    }
}

package com.neo.neo_downloader_2

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val autoStart = prefs.getBoolean("flutter.ndm_autostart", true)
            if (autoStart) {
                // Keep service cold until user resumes or queues exist; avoids Android 12+ background start crash
            }
        }
    }
}

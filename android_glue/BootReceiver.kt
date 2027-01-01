package com.neo.ndm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.io.File

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val autoStart = prefs.getBoolean("flutter.ndm_autostart", true)
            val storage = File(context.filesDir, "app_flutter/native_download_manager").absolutePath
            val hasRecoverableDownloads = runCatching {
                NativeEngineBridge().managerHasRecoverableRecords(storage)
            }.getOrDefault(false)
            if (autoStart && hasRecoverableDownloads) {
                val service = Intent(context, DownloadForegroundService::class.java).apply {
                    action = DownloadForegroundService.ACTION_RECOVER
                }
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(service)
                    else context.startService(service)
                } catch (_: Exception) {
                }
            }
        }
    }
}

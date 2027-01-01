package com.neo.ndm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.Handler
import android.os.Looper
import org.json.JSONArray
import androidx.core.app.NotificationCompat
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

class DownloadForegroundService : Service() {
    private val nativeEngine = NativeEngineBridge()

    companion object {
        const val CHANNEL_ID = "ndm_downloads"
        const val NOTIF_ID = 1001
        const val ACTION_UPDATE = "com.neo.ndm.ACTION_UPDATE"
        const val ACTION_STOP = "com.neo.ndm.ACTION_STOP"
        const val ACTION_RECOVER = "com.neo.ndm.ACTION_RECOVER"
        const val ACTION_PAUSE_ALL_BROADCAST = "com.neo.ndm.ACTION_PAUSE_ALL_BROADCAST"
        const val ACTION_STOP_ALL_BROADCAST = "com.neo.ndm.ACTION_STOP_ALL_BROADCAST"
        const val ACTION_RESUME_ALL_BROADCAST = "com.neo.ndm.ACTION_RESUME_ALL_BROADCAST"
        const val ACTION_ITEM_PAUSE = "com.neo.ndm.ACTION_ITEM_PAUSE"
        const val ACTION_ITEM_RESUME = "com.neo.ndm.ACTION_ITEM_RESUME"
        const val ACTION_ITEM_CANCEL = "com.neo.ndm.ACTION_ITEM_CANCEL"

        const val EXTRA_ACTIVE_COUNT = "activeCount"
        const val EXTRA_PENDING_COUNT = "pendingCount"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        const val EXTRA_PROGRESS = "progress"

        fun update(context: Context, activeCount: Int, pendingCount: Int, title: String, text: String, progress: Int) {
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_ACTIVE_COUNT, activeCount)
                putExtra(EXTRA_PENDING_COUNT, pendingCount)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_PROGRESS, progress)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                else context.startService(intent)
            } catch (_: Exception) {
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val downloadNotificationIds = mutableMapOf<Long, Int>()
    private var nativeListenerRegistered = false
    @Volatile private var uiActiveCount = 0
    @Volatile private var uiPendingCount = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    private fun initializeNativeRuntime(recoverExisting: Boolean = false): Boolean {
        val storage = File(filesDir, "app_flutter/native_download_manager").absolutePath
        if (nativeEngine.managerInit(storage) != 0) return false
        if (!nativeListenerRegistered) {
            nativeListenerRegistered = nativeEngine.registerDownloadEventReceiver(this)
        }
        return !recoverExisting || nativeEngine.managerRecover() == 0
    }

    @Suppress("unused")
    fun onNativeDownloadEvent(kind: Int, id: Long, status: Int, downloaded: Long, total: Long, hasError: Boolean) {
        handler.post {
            if (kind == 7) {
                downloadNotificationIds.remove(id)?.let {
                    (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(it)
                }
                refreshAggregateNotification()
                return@post
            }
            val item = runCatching {
                val items = JSONArray(nativeEngine.managerItemsJson())
                (0 until items.length()).map { items.getJSONObject(it) }.firstOrNull { it.optLong("id", -1) == id }
            }.getOrNull()
            val title = item?.optString("name")?.takeIf { it.isNotBlank() } ?: "Download $id"
            val percent = if (total > 0) ((downloaded.coerceAtLeast(0) * 100L) / total).coerceIn(0, 100).toInt() else 0
            val statusText = when (kind) {
                0 -> "Added"
                1 -> "Starting"
                2 -> "Paused"
                3 -> "Resuming"
                4 -> if (total > 0) "$percent% · ${downloaded / 1024} KB" else "Downloading · ${downloaded / 1024} KB"
                5 -> "Completed"
                6 -> if (hasError) "Download failed" else "Failed"
                else -> "Download status updated"
            }
            val notificationId = downloadNotificationIds.getOrPut(id) { 2000 + (id % 100000).toInt() }
            val builder = NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle(title)
                .setContentText(statusText)
                .setOnlyAlertOnce(true)
                .setOngoing(kind in setOf(1, 3, 4))
                .setAutoCancel(kind in setOf(5, 6))
            if (kind == 4 && total > 0) builder.setProgress(100, percent, false)
            else if (kind in setOf(1, 3, 4)) builder.setProgress(100, 0, true)
            val action = when (kind) {
                2 -> ACTION_ITEM_RESUME
                5, 6, 7 -> null
                else -> ACTION_ITEM_PAUSE
            }
            if (action != null) {
                val actionIntent = Intent(this, DownloadForegroundService::class.java).apply {
                    this.action = action
                    putExtra("downloadId", id)
                }
                val pending = PendingIntent.getService(this, 3000 + (id % 100000).toInt(), actionIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                builder.addAction(android.R.drawable.ic_media_pause, if (action == ACTION_ITEM_PAUSE) "Pause" else "Resume", pending)
            }
            if (kind !in setOf(5, 6, 7)) {
                val cancelIntent = Intent(this, DownloadForegroundService::class.java).apply {
                    this.action = ACTION_ITEM_CANCEL
                    putExtra("downloadId", id)
                }
                val pending = PendingIntent.getService(this, 4000 + (id % 100000).toInt(), cancelIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Cancel", pending)
            }
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(notificationId, builder.build())
            refreshAggregateNotification()
        }
    }

    @Suppress("unused")
    fun onNativeRemuxToMp4(inputPath: String, outputPath: String, timeoutMinutes: Long): Boolean =
        FfmpegBridge.remuxToMp4Blocking(inputPath, outputPath, timeoutMinutes)

    @Suppress("unused")
    fun onNativeYtDlpFallback(
        pageUrl: String,
        outputPath: String,
        userAgent: String,
        headersRaw: String,
        formatId: String,
        infoJsonPath: String,
        preferCookies: Boolean,
        processId: String,
    ): Boolean {
        val done = CountDownLatch(1)
        val succeeded = AtomicBoolean(false)
        YtDlpBridge.downloadToFileAsync(
            this, pageUrl, outputPath, userAgent, headersRaw, formatId, infoJsonPath,
            preferCookies, processId, { _, _ -> },
            { succeeded.set(true); done.countDown() }, { done.countDown() },
        )
        return try {
            done.await(20, TimeUnit.MINUTES) && succeeded.get()
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            false
        }
    }

    private fun refreshAggregateNotification() {
        val active = uiActiveCount + nativeActiveCount()
        val pending = uiPendingCount + nativePendingCount()
        val totalWork = active + pending
        if (totalWork == 0) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }
        val label = if (active > 0) "$active active · $pending pending" else "$pending pending download(s)"
        val notification = buildNotification(totalWork, "NDM downloads", label, 0)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else startForeground(NOTIF_ID, notification)
    }

    private fun nativeActiveCount(): Int = runCatching {
            val items = JSONArray(nativeEngine.managerItemsJson())
            (0 until items.length()).count {
                val item = items.getJSONObject(it)
                item.optInt("status", 0) == 3 && item.optInt("job_phase", 5) in 0..3
            }
        }.getOrDefault(0)

    private fun nativePendingCount(): Int = runCatching {
        val items = JSONArray(nativeEngine.managerItemsJson())
        (0 until items.length()).count { items.getJSONObject(it).optInt("status", 0) == 1 }
    }.getOrDefault(0)

    private fun totalWorkCount(): Int = uiActiveCount + uiPendingCount + nativeActiveCount() + nativePendingCount()

    private fun stopIfIdle(startId: Int = 0, shutDownRuntime: Boolean = false): Boolean {
        if (totalWorkCount() != 0) return false
        stopForeground(STOP_FOREGROUND_REMOVE)
        if (shutDownRuntime) {
            if (nativeListenerRegistered) nativeEngine.unregisterDownloadEventReceiver()
            nativeListenerRegistered = false
            nativeEngine.managerShutdown()
        }
        if (startId > 0) stopSelf(startId) else stopSelf()
        return true
    }

    private fun promoteImmediately() {
        val notification = buildNotification(1, "NDM downloads", "Updating download status…", 0)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIF_ID, notification)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // startForegroundService() has a short deadline. Promote before native initialization,
        // item queries, or notification updates can block the service start path.
        promoteImmediately()
        when (intent?.action) {
            ACTION_RECOVER -> {
                val pending = buildNotification(1, "NDM", "Recovering downloads", 0)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(NOTIF_ID, pending, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
                } else startForeground(NOTIF_ID, pending)
                if (initializeNativeRuntime(recoverExisting = true)) refreshAggregateNotification()
                return START_STICKY
            }
            ACTION_STOP -> {
                if (!stopIfIdle(startId, shutDownRuntime = true)) refreshAggregateNotification()
                return START_NOT_STICKY
            }
            ACTION_ITEM_PAUSE, ACTION_ITEM_RESUME, ACTION_ITEM_CANCEL -> {
                initializeNativeRuntime()
                val id = intent.getLongExtra("downloadId", -1L)
                when (intent.action) {
                    ACTION_ITEM_PAUSE -> nativeEngine.managerPause(id)
                    ACTION_ITEM_RESUME -> nativeEngine.managerResume(id)
                    ACTION_ITEM_CANCEL -> nativeEngine.managerCancel(id)
                }
                refreshAggregateNotification()
            }
            ACTION_UPDATE -> {
                initializeNativeRuntime()
                uiActiveCount = intent.getIntExtra(EXTRA_ACTIVE_COUNT, 0).coerceAtLeast(0)
                uiPendingCount = intent.getIntExtra(EXTRA_PENDING_COUNT, 0).coerceAtLeast(0)
                val count = totalWorkCount()
                if (count == 0) {
                    stopIfIdle(startId)
                    return START_NOT_STICKY
                }
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "NDM Download"
                val text = intent.getStringExtra(EXTRA_TEXT) ?: ""
                val progress = intent.getIntExtra(EXTRA_PROGRESS, 0).coerceIn(0, 100)
                val notif = buildNotification(count, title, text, progress)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
                } else {
                    startForeground(NOTIF_ID, notif)
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (nativeListenerRegistered) nativeEngine.unregisterDownloadEventReceiver()
        nativeListenerRegistered = false
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopIfIdle(shutDownRuntime = true)
        super.onTaskRemoved(rootIntent)
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "NDM Downloads",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Live download progress notifications"
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(ch)
        }
    }

    private fun buildNotification(activeCount: Int, title: String, text: String, progress: Int) =
        run {
            val openAppIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPi = PendingIntent.getActivity(
                this,
                0,
                openAppIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val pausePi = PendingIntent.getBroadcast(
                this,
                1,
                Intent(ACTION_PAUSE_ALL_BROADCAST).setPackage(packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val stopPi = PendingIntent.getBroadcast(
                this,
                2,
                Intent(ACTION_STOP_ALL_BROADCAST).setPackage(packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val header = if (activeCount > 1) "$title (+${activeCount - 1} more)" else title
            NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle(header)
                .setContentText(text)
                .setContentIntent(openPi)
                .setOnlyAlertOnce(true)
                .setOngoing(true)
                .setProgress(100, progress, progress == 0)
                .addAction(android.R.drawable.ic_media_pause, "Pause All", pausePi)
                .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stopPi)
                .addAction(android.R.drawable.ic_media_play, "Resume All", PendingIntent.getBroadcast(
                    this, 3, Intent(ACTION_RESUME_ALL_BROADCAST).setPackage(packageName),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
                .build()
        }
}

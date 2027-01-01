package com.neo.ndm

import android.Manifest
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.PowerManager
import android.provider.Settings
import android.webkit.MimeTypeMap
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewDatabase
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        init {
            System.loadLibrary("ndm_engine")
        }

        private const val CHANNEL = "com.neo.ndm/android"
        private const val REQ_STORAGE = 2001
        private const val REQ_NOTIF = 2002
        private const val BROWSER_ALIAS = "com.neo.ndm.BrowserAlias"
    }

    private var methodChannel: MethodChannel? = null
    private var pendingPermResult: MethodChannel.Result? = null
    private var initialSharedUrl: String? = null
    private var initialBrowserLaunch = false
    private var notifReceiverRegistered = false

    private val notifActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                DownloadForegroundService.ACTION_PAUSE_ALL_BROADCAST -> {
                    methodChannel?.invokeMethod("onNotificationPauseAll", null)
                }
                DownloadForegroundService.ACTION_STOP_ALL_BROADCAST -> {
                    methodChannel?.invokeMethod("onNotificationStopAll", null)
                    DownloadForegroundService.stop(this@MainActivity)
                }
                DownloadForegroundService.ACTION_RESUME_ALL_BROADCAST -> {
                    methodChannel?.invokeMethod("onNotificationResumeAll", null)
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialSharedUrl = extractSharedUrl(intent)
        initialBrowserLaunch = isBrowserLauncherIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isBrowserLauncherIntent(intent)) {
            methodChannel?.invokeMethod("onBrowserLaunch", null)
            return
        }
        if (intent.action == Intent.ACTION_MAIN &&
            intent.component?.className == MainActivity::class.java.name
        ) {
            methodChannel?.invokeMethod("onHomeLaunch", null)
            return
        }
        val url = extractSharedUrl(intent)
        if (!url.isNullOrBlank()) {
            methodChannel?.invokeMethod("onSharedUrl", url)
        }
    }

    private fun isBrowserLauncherIntent(intent: Intent?): Boolean =
        intent?.component?.className == BROWSER_ALIAS

    private fun extractSharedUrl(intent: Intent?): String? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_SEND -> {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() ?: return null
                Regex("https?://\\S+").find(text)?.value ?: text
            }
            Intent.ACTION_VIEW -> {
                val data = intent.dataString?.trim()
                if (!data.isNullOrEmpty() && (data.startsWith("http://") || data.startsWith("https://"))) {
                    data
                } else null
            }
            else -> null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = ch

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "ndm/native_webview",
            NdmNativeWebViewFactory(flutterEngine.dartExecutor.binaryMessenger),
        )

        if (!notifReceiverRegistered) {
            val filter = IntentFilter().apply {
                addAction(DownloadForegroundService.ACTION_PAUSE_ALL_BROADCAST)
                addAction(DownloadForegroundService.ACTION_STOP_ALL_BROADCAST)
                addAction(DownloadForegroundService.ACTION_RESUME_ALL_BROADCAST)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(notifActionReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(notifActionReceiver, filter)
            }
            notifReceiverRegistered = true
        }

        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAdBlockHosts" -> {
                    val hosts = call.argument<List<String>>("hosts") ?: emptyList()
                    NdmAdBlocker.setDynamicHosts(hosts)
                    result.success(true)
                }
                "getInitialSharedUrl" -> {
                    val u = initialSharedUrl
                    initialSharedUrl = null
                    result.success(u)
                }
                "getCookiesForUrl" -> {
                    val url = call.argument<String>("url").orEmpty()
                    result.success(if (url.startsWith("http://") || url.startsWith("https://")) CookieManager.getInstance().getCookie(url).orEmpty() else "")
                }
                "isBrowserLauncherIntent" -> {
                    result.success(initialBrowserLaunch)
                    initialBrowserLaunch = false
                }
                "clearBrowserData" -> {
                    runCatching {
                        WebStorage.getInstance().deleteAllData()
                        WebViewDatabase.getInstance(this).clearHttpAuthUsernamePassword()
                        WebView(this).apply {
                            clearCache(true)
                            clearHistory()
                            clearFormData()
                            destroy()
                        }
                    }
                    CookieManager.getInstance().removeAllCookies {
                        CookieManager.getInstance().flush()
                        result.success(true)
                    }
                }

                "isStoragePermissionGranted" -> {
                    result.success(checkStorageGranted())
                }

                "requestStoragePermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        if (Environment.isExternalStorageManager()) {
                            result.success(true)
                        } else {
                            try {
                                val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                                startActivity(intent)
                            } catch (_: Exception) {
                                try {
                                    startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                                } catch (_: Exception) {
                                }
                            }
                            result.success(Environment.isExternalStorageManager())
                        }
                    } else {
                        val perm = Manifest.permission.WRITE_EXTERNAL_STORAGE
                        if (ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else {
                            pendingPermResult = result
                            ActivityCompat.requestPermissions(this, arrayOf(perm), REQ_STORAGE)
                        }
                    }
                }

                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val perm = Manifest.permission.POST_NOTIFICATIONS
                        if (ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else {
                            pendingPermResult = result
                            ActivityCompat.requestPermissions(this, arrayOf(perm), REQ_NOTIF)
                        }
                    } else {
                        result.success(true)
                    }
                }

                "openAppSettings" -> {
                    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.fromParts("package", packageName, null)
                    }
                    startActivity(intent)
                    result.success(null)
                }

                "isBatteryOptimizationIgnored" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }

                "requestIgnoreBatteryOptimization" -> {
                    try {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                        }
                    } catch (_: Exception) {
                    }
                    result.success(null)
                }

                "updateNotification" -> {
                    val activeCount = call.argument<Int>("activeCount") ?: 0
                    val pendingCount = call.argument<Int>("pendingCount") ?: 0
                    val title = call.argument<String>("title") ?: "NDM Download"
                    val text = call.argument<String>("text") ?: ""
                    val progress = (call.argument<Int>("progress") ?: 0).coerceIn(0, 100)
                    DownloadForegroundService.update(this, activeCount, pendingCount, title, text, progress)
                    result.success(null)
                }

                "stopNotification" -> {
                    DownloadForegroundService.stop(this)
                    result.success(null)
                }

                "openFile" -> {
                    val path = call.argument<String>("path") ?: ""
                    result.success(openFileWithProvider(path))
                }

                "openFolder" -> {
                    val folderPath = call.argument<String>("path") ?: ""
                    result.success(openFolderSafely(folderPath))
                }

                "shareFiles" -> {
                    val paths = call.argument<List<String>>("paths") ?: emptyList()
                    shareFilesWithProvider(paths)
                    result.success(null)
                }

                "shareText" -> {
                    val text = call.argument<String>("text") ?: ""
                    if (text.isNotEmpty()) {
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        startActivity(Intent.createChooser(intent, "Share link"))
                    }
                    result.success(null)
                }

                "setBrowserLauncherIconEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    try {
                        val state = if (enabled) {
                            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                        } else {
                            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                        }
                        packageManager.setComponentEnabledSetting(
                            ComponentName(this, BROWSER_ALIAS),
                            state,
                            PackageManager.DONT_KILL_APP
                        )
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "ytdlpExtract" -> {
                    val url = call.argument<String>("url") ?: ""
                    val ua = call.argument<String>("userAgent")
                    YtDlpBridge.extractFormatsAsync(
                        context = this,
                        pageUrl = url,
                        userAgent = ua,
                        onSuccess = { list ->
                            runOnUiThread { result.success(list) }
                        },
                        onError = { msg ->
                            runOnUiThread { result.error("YTDLP_ERR", msg, null) }
                        }
                    )
                }

                "ytdlpCancel" -> {
                    YtDlpBridge.cancel()
                    result.success(null)
                }

                "ytdlpCancelDownload" -> {
                    val processId = call.argument<String>("processId") ?: "ndm_ytdlp_dl"
                    YtDlpBridge.cancelDownload(processId)
                    result.success(null)
                }

                "ytdlpDownload" -> {
                    val url = call.argument<String>("url") ?: ""
                    val outputPath = call.argument<String>("outputPath") ?: ""
                    val ua = call.argument<String>("userAgent")
                    val headersRaw = call.argument<String>("headersRaw") ?: ""
                    val formatId = call.argument<String>("formatId")
                    val infoJsonPath = call.argument<String>("infoJsonPath")
                    val preferCookies = call.argument<Boolean>("preferCookies") ?: false
                    val processId = call.argument<String>("processId") ?: "ndm_ytdlp_dl"
                    YtDlpBridge.downloadToFileAsync(
                        context = this,
                        pageUrl = url,
                        outputPath = outputPath,
                        userAgent = ua,
                        headersRaw = headersRaw,
                        formatId = formatId,
                        infoJsonPath = infoJsonPath,
                        preferCookies = preferCookies,
                        processId = processId,
                        onProgress = { pct, line ->
                            runOnUiThread {
                                ch.invokeMethod(
                                    "onYtDlpProgress",
                                    mapOf(
                                        "processId" to processId,
                                        "progress" to pct.toDouble(),
                                        "line" to line,
                                    )
                                )
                            }
                        },
                        onSuccess = { savedPath ->
                            runOnUiThread { result.success(savedPath) }
                        },
                        onError = { msg ->
                            runOnUiThread { result.error("YTDLP_DL_ERR", msg, null) }
                        }
                    )
                }

                "ffmpegRemuxToMp4" -> {
                    val input = call.argument<String>("inputPath") ?: ""
                    val output = call.argument<String>("outputPath") ?: ""
                    FfmpegBridge.remuxToMp4Async(input, output) { ok ->
                        runOnUiThread { result.success(ok) }
                    }
                }

                "ffmpegMergeVA" -> {
                    val video = call.argument<String>("videoPath") ?: ""
                    val audio = call.argument<String>("audioPath") ?: ""
                    val output = call.argument<String>("outputPath") ?: ""
                    val isMp4 = call.argument<Boolean>("isMp4") ?: true
                    FfmpegBridge.mergeVideoAndAudioAsync(video, audio, output, isMp4) { ok ->
                        runOnUiThread { result.success(ok) }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun checkStorageGranted(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.WRITE_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun fileToContentUri(file: File): Uri {
        return FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
    }

    private fun openFileWithProvider(path: String): Boolean {
        val file = File(path)
        if (!file.exists()) return false
        return try {
            val uri = fileToContentUri(file)
            val ext = file.extension.lowercase()
            val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openFolderSafely(folderPath: String): Boolean {
        return try {
            val dir = File(folderPath)
            val uri = if (dir.exists()) fileToContentUri(dir) else Uri.parse("content://com.android.externalstorage.documents/root/primary")
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "resource/folder")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS))
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun shareFilesWithProvider(paths: List<String>) {
        val uris = ArrayList<Uri>()
        for (p in paths) {
            val f = File(p)
            if (f.exists()) {
                try {
                    uris.add(fileToContentUri(f))
                } catch (_: Exception) {
                }
            }
        }
        if (uris.isEmpty()) return
        try {
            val intent = if (uris.size == 1) {
                Intent(Intent.ACTION_SEND).apply {
                    type = "*/*"
                    putExtra(Intent.EXTRA_STREAM, uris.first())
                }
            } else {
                Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                    type = "*/*"
                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                }
            }
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(Intent.createChooser(intent, "Share"))
        } catch (_: Exception) {
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_STORAGE || requestCode == REQ_NOTIF) {
            val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermResult?.success(granted)
            pendingPermResult = null
        }
    }

    override fun onDestroy() {
        if (isFinishing) DownloadForegroundService.stop(this)
        if (notifReceiverRegistered) {
            try {
                unregisterReceiver(notifActionReceiver)
            } catch (_: Exception) {
            }
            notifReceiverRegistered = false
        }
        super.onDestroy()
    }
}

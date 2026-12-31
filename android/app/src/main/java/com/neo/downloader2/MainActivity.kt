package com.neo.downloader2

import android.annotation.SuppressLint
import android.content.Intent
import android.os.Bundle
import android.os.Environment
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.neo.downloader2.ui.theme.NeoTheme
import kotlinx.coroutines.delay
import org.json.JSONArray
import java.io.ByteArrayInputStream

data class DownloadRow(
    val id: Long,
    val name: String,
    val url: String,
    val kind: String,
    val status: String,
    val downloadedBytes: Long,
    val contentLength: Long,
    val speedBps: Double,
    val progressPercent: Double,
    val totalParts: Int
)

class MainActivity : ComponentActivity() {

    private val httpBridge = NativeHttpClient()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val stateDir = filesDir.resolve("neo_state").absolutePath
        NativeEngine.nativeInit(stateDir, httpBridge)
        // Load baseline adblock rules into the C++20 AdBlockEngine.
        NativeEngine.nativeLoadAdBlockRules(
            """
            ||doubleclick.net^
            ||googlesyndication.com^
            ||adservice.google.com^
            0.0.0.0 ads.yahoo.com
            """.trimIndent()
        )

        val downloadDir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)?.absolutePath
            ?: filesDir.resolve("downloads").absolutePath

        setContent {
            NeoTheme {
                NeoApp(
                    downloadDir = downloadDir,
                    onEnsureService = {
                        runCatching { startService(Intent(this, DownloadService::class.java)) }
                    }
                )
            }
        }
    }
}

private fun parseSnapshots(json: String): List<DownloadRow> {
    val result = mutableListOf<DownloadRow>()
    runCatching {
        val arr = JSONArray(json)
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            result.add(
                DownloadRow(
                    id = o.optLong("id"),
                    name = o.optString("name", "download"),
                    url = o.optString("url"),
                    kind = o.optString("kind", "http"),
                    status = o.optString("status", "added"),
                    downloadedBytes = o.optLong("downloaded_bytes"),
                    contentLength = o.optLong("content_length", -1),
                    speedBps = o.optDouble("speed_bps", 0.0),
                    progressPercent = o.optDouble("progress_percent", 0.0),
                    totalParts = o.optInt("total_parts", 0)
                )
            )
        }
    }
    return result
}

private fun formatBytes(bytes: Long): String {
    if (bytes < 0) return "?"
    val kb = 1024.0
    val mb = kb * 1024.0
    val gb = mb * 1024.0
    return when {
        bytes >= gb -> String.format("%.2f GB", bytes / gb)
        bytes >= mb -> String.format("%.2f MB", bytes / mb)
        bytes >= kb -> String.format("%.1f KB", bytes / kb)
        else -> "$bytes B"
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun NeoApp(downloadDir: String, onEnsureService: () -> Unit) {
    var tab by remember { mutableIntStateOf(0) }
    var downloads by remember { mutableStateOf<List<DownloadRow>>(emptyList()) }
    var showAddDialog by remember { mutableStateOf(false) }
    var newUrl by remember { mutableStateOf("") }
    var newName by remember { mutableStateOf("") }
    var speedLimitKb by remember { mutableStateOf("0") }
    var grabbedUrl by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        while (true) {
            downloads = parseSnapshots(NativeEngine.nativeGetSnapshotsJson())
            delay(500)
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Neo Downloader 2 (C++)", fontWeight = FontWeight.Bold) }
            )
        },
        floatingActionButton = {
            if (tab == 0) {
                FloatingActionButton(onClick = { showAddDialog = true }) {
                    Icon(Icons.Default.Add, contentDescription = "Add download")
                }
            }
        },
        bottomBar = {
            NavigationBar {
                NavigationBarItem(
                    selected = tab == 0,
                    onClick = { tab = 0 },
                    icon = { Icon(Icons.Default.Download, contentDescription = null) },
                    label = { Text("Downloads") }
                )
                NavigationBarItem(
                    selected = tab == 1,
                    onClick = { tab = 1 },
                    icon = { Icon(Icons.Default.Language, contentDescription = null) },
                    label = { Text("Browser") }
                )
                NavigationBarItem(
                    selected = tab == 2,
                    onClick = { tab = 2 },
                    icon = { Icon(Icons.Default.Settings, contentDescription = null) },
                    label = { Text("Settings") }
                )
            }
        }
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (tab) {
                0 -> DownloadsList(downloads)
                1 -> BuiltInBrowser(
                    grabbedUrl = grabbedUrl,
                    onMediaGrabbed = { grabbedUrl = it },
                    onDownloadGrabbed = { url ->
                        onEnsureService()
                        NativeEngine.nativeAddDownload(url, downloadDir, "", "default", 4)
                        grabbedUrl = null
                        tab = 0
                    }
                )
                2 -> SettingsScreen(
                    speedLimitKb = speedLimitKb,
                    onSpeedLimitChange = { speedLimitKb = it },
                    onApplySpeedLimit = {
                        val kb = speedLimitKb.toLongOrNull() ?: 0L
                        NativeEngine.nativeSetSpeedLimit(kb * 1024L)
                    }
                )
            }
        }
    }

    if (showAddDialog) {
        AlertDialog(
            onDismissRequest = { showAddDialog = false },
            title = { Text("Add Download") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = newUrl,
                        onValueChange = { newUrl = it },
                        label = { Text("HTTP / HLS (.m3u8) URL") },
                        singleLine = true
                    )
                    OutlinedTextField(
                        value = newName,
                        onValueChange = { newName = it },
                        label = { Text("Filename (optional)") },
                        singleLine = true
                    )
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val url = newUrl.trim()
                        if (url.isNotEmpty()) {
                            onEnsureService()
                            NativeEngine.nativeAddDownload(url, downloadDir, newName.trim(), "default", 4)
                            newUrl = ""
                            newName = ""
                            showAddDialog = false
                        }
                    }
                ) { Text("Download") }
            },
            dismissButton = {
                TextButton(onClick = { showAddDialog = false }) { Text("Cancel") }
            }
        )
    }
}

@Composable
private fun DownloadsList(items: List<DownloadRow>) {
    if (items.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("No downloads yet. Tap + to start!")
        }
        return
    }
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        items(items, key = { it.id }) { row ->
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(14.dp)) {
                    Text(row.name, fontWeight = FontWeight.SemiBold, maxLines = 1)
                    Spacer(Modifier.height(4.dp))
                    Text(
                        "${row.kind.uppercase()} • ${row.status.uppercase()} • ${formatBytes(row.downloadedBytes)} / ${formatBytes(row.contentLength)} • ${row.totalParts} parts",
                        style = MaterialTheme.typography.bodySmall
                    )
                    Spacer(Modifier.height(8.dp))
                    LinearProgressIndicator(
                        progress = { (row.progressPercent / 100.0).toFloat().coerceIn(0f, 1f) },
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(8.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (row.status == "downloading") {
                            OutlinedButton(onClick = { NativeEngine.nativePauseDownload(row.id) }) {
                                Text("Pause")
                            }
                        } else if (row.status != "completed") {
                            Button(onClick = { NativeEngine.nativeStartDownload(row.id) }) {
                                Text("Resume")
                            }
                        }
                        TextButton(onClick = { NativeEngine.nativeRemoveDownload(row.id, false) }) {
                            Text("Remove")
                        }
                    }
                }
            }
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun BuiltInBrowser(
    grabbedUrl: String?,
    onMediaGrabbed: (String) -> Unit,
    onDownloadGrabbed: (String) -> Unit
) {
    var address by remember { mutableStateOf("https://example.com") }
    var webViewRef by remember { mutableStateOf<WebView?>(null) }

    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            OutlinedTextField(
                value = address,
                onValueChange = { address = it },
                modifier = Modifier.weight(1f),
                singleLine = true,
                label = { Text("URL") }
            )
            Button(onClick = {
                val target = if (address.startsWith("http")) address else "https://$address"
                webViewRef?.loadUrl(target)
            }) { Text("Go") }
        }

        if (grabbedUrl != null) {
            Card(modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text("Media detected!", modifier = Modifier.weight(1f))
                    Button(onClick = { onDownloadGrabbed(grabbedUrl) }) {
                        Text("Download")
                    }
                }
            }
        }

        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { ctx ->
                WebView(ctx).apply {
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.allowFileAccess = false
                    webViewClient = object : WebViewClient() {
                        override fun shouldInterceptRequest(
                            view: WebView?,
                            request: WebResourceRequest?
                        ): WebResourceResponse? {
                            val reqUrl = request?.url?.toString() ?: return null
                            if (NativeEngine.nativeShouldBlockUrl(reqUrl)) {
                                return WebResourceResponse(
                                    "text/plain", "utf-8", 204, "Blocked",
                                    emptyMap(), ByteArrayInputStream(ByteArray(0))
                                )
                            }
                            val lower = reqUrl.lowercase()
                            if (lower.contains(".m3u8") || lower.endsWith(".mp4") || lower.endsWith(".mkv") || lower.endsWith(".mp3")) {
                                view?.post { onMediaGrabbed(reqUrl) }
                            }
                            return super.shouldInterceptRequest(view, request)
                        }
                    }
                    loadUrl(address)
                    webViewRef = this
                }
            }
        )
    }
}

@Composable
private fun SettingsScreen(
    speedLimitKb: String,
    onSpeedLimitChange: (String) -> Unit,
    onApplySpeedLimit: () -> Unit
) {
    Column(
        modifier = Modifier.fillMaxSize().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("Engine Settings", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
        OutlinedTextField(
            value = speedLimitKb,
            onValueChange = onSpeedLimitChange,
            label = { Text("Global Speed Limit (KB/s, 0 = Unlimited)") },
            singleLine = true,
            modifier = Modifier.fillMaxWidth()
        )
        Button(onClick = onApplySpeedLimit) {
            Text("Apply Speed Limit")
        }
        HorizontalDivider()
        Text("Core Engine: C++20 via Android NDK + CMake")
        Text("Features: Multi-connection HTTP, dynamic splitting, HLS (.m3u8), queues, AdBlock, SHA-256 updater.")
    }
}

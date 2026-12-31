package com.neo.neo_downloader_2

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import android.webkit.CookieManager
import android.webkit.URLUtil
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebStorage
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream
import java.util.Locale

class NdmNativeWebViewFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<String, Any?> ?: emptyMap()
        return NdmNativeWebView(context, messenger, viewId, params)
    }
}

@SuppressLint("SetJavaScriptEnabled")
class NdmNativeWebView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    params: Map<String, Any?>,
) : PlatformView, MethodChannel.MethodCallHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "ndm/native_webview_$viewId")
    private val webView = WebView(context)

    @Volatile
    private var adBlockEnabled: Boolean = params["adBlock"] as? Boolean ?: true
    @Volatile
    private var currentPageUrl: String = params["initialUrl"] as? String ?: ""
    @Volatile
    private var defaultUserAgent: String = ""
    @Volatile
    private var incognito: Boolean = params["incognito"] as? Boolean ?: false

    private val sniffedUrls = LinkedHashSet<String>()
    private var pullStartY = 0f
    private var pullToRefreshReady = false

    init {
        channel.setMethodCallHandler(this)
        val settings = webView.settings
        defaultUserAgent = settings.userAgentString
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.mediaPlaybackRequiresUserGesture = false
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
        settings.useWideViewPort = true
        settings.loadWithOverviewMode = true
        settings.builtInZoomControls = true
        settings.displayZoomControls = false
        settings.setSupportMultipleWindows(false)
        webView.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    pullStartY = event.y
                    pullToRefreshReady = view.scrollY == 0
                }
                MotionEvent.ACTION_MOVE -> {
                    if (view.scrollY > 0 || event.y < pullStartY) pullToRefreshReady = false
                }
                MotionEvent.ACTION_UP -> {
                    val pullDistance = event.y - pullStartY
                    if (pullToRefreshReady && view.scrollY == 0 &&
                        pullDistance > 96 * context.resources.displayMetrics.density
                    ) {
                        webView.reload()
                    }
                    pullToRefreshReady = false
                }
                MotionEvent.ACTION_CANCEL -> pullToRefreshReady = false
            }
            false
        }
        if (incognito) {
            settings.cacheMode = WebSettings.LOAD_NO_CACHE
            CookieManager.getInstance().setAcceptThirdPartyCookies(webView, false)
        } else {
            CookieManager.getInstance().setAcceptThirdPartyCookies(webView, true)
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                mainHandler.post {
                    channel.invokeMethod("onProgress", mapOf("progress" to newProgress))
                }
            }

            override fun onReceivedTitle(view: WebView?, title: String?) {
                mainHandler.post {
                    channel.invokeMethod("onTitle", mapOf("title" to (title ?: "")))
                }
            }
        }

        webView.webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                val u = url.orEmpty()
                currentPageUrl = u
                synchronized(sniffedUrls) { sniffedUrls.clear() }
                mainHandler.post {
                    channel.invokeMethod("onPageStarted", mapOf("url" to u))
                }
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                val u = url.orEmpty()
                currentPageUrl = u
                mainHandler.post {
                    channel.invokeMethod("onPageFinished", mapOf("url" to u))
                }
            }

            override fun shouldInterceptRequest(
                view: WebView?,
                request: WebResourceRequest?,
            ): WebResourceResponse? {
                val req = request ?: return null
                val url = req.url?.toString().orEmpty()
                if (url.isEmpty()) return null

                // Real sub-resource AdBlock (OG AdBlocker.kt parity)
                if (adBlockEnabled && NdmAdBlocker.shouldBlock(url, currentPageUrl, req.isForMainFrame)) {
                    mainHandler.post {
                        channel.invokeMethod("onAdBlocked", mapOf("url" to url))
                    }
                    return WebResourceResponse(
                        "text/plain",
                        "utf-8",
                        ByteArrayInputStream(ByteArray(0)),
                    )
                }

                // Real network-level media sniffer with cookies & headers
                if (isUsefulMediaUrl(url)) {
                    val isNew = synchronized(sniffedUrls) { sniffedUrls.add(url) }
                    if (isNew) {
                        val cookies = runCatching {
                            CookieManager.getInstance().getCookie(url).orEmpty()
                        }.getOrDefault("")
                        val hdrs = LinkedHashMap<String, String>()
                        req.requestHeaders?.forEach { (k, v) ->
                            if (!k.equals("Range", true) && v.isNotBlank()) hdrs[k] = v
                        }
                        if (cookies.isNotBlank() && hdrs.keys.none { it.equals("Cookie", true) }) {
                            hdrs["Cookie"] = cookies
                        }
                        if (currentPageUrl.isNotBlank() && hdrs.keys.none { it.equals("Referer", true) }) {
                            hdrs["Referer"] = currentPageUrl
                        }
                        val headersText = hdrs.entries.joinToString("\n") { "${it.key}: ${it.value}" }
                        mainHandler.post {
                            channel.invokeMethod(
                                "onMediaSniffed",
                                mapOf(
                                    "url" to url,
                                    "headers" to headersText,
                                    "pageUrl" to currentPageUrl,
                                ),
                            )
                        }
                    }
                }
                return super.shouldInterceptRequest(view, request)
            }
        }

        // Real Android DownloadListener (URLUtil.guessFileName + Content-Disposition + mimeType)
        webView.setDownloadListener { url, userAgent, contentDisposition, mimeType, contentLength ->
            val guessedName = runCatching {
                URLUtil.guessFileName(url, contentDisposition, mimeType)
            }.getOrDefault("download.bin")
            val cookies = runCatching {
                CookieManager.getInstance().getCookie(url).orEmpty()
            }.getOrDefault("")
            val hdrs = ArrayList<String>()
            if (!userAgent.isNullOrBlank()) hdrs.add("User-Agent: $userAgent")
            if (currentPageUrl.isNotBlank()) hdrs.add("Referer: $currentPageUrl")
            if (cookies.isNotBlank()) hdrs.add("Cookie: $cookies")
            mainHandler.post {
                channel.invokeMethod(
                    "onDownloadStart",
                    mapOf(
                        "url" to url,
                        "filename" to guessedName,
                        "mimeType" to (mimeType ?: ""),
                        "contentLength" to contentLength,
                        "headers" to hdrs.joinToString("\n"),
                    ),
                )
            }
        }

        if (currentPageUrl.isNotBlank()) {
            webView.loadUrl(currentPageUrl)
        }
    }

    private fun isUsefulMediaUrl(url: String): Boolean {
        val lower = url.substringBefore('#').lowercase(Locale.US)
        if (!lower.startsWith("http://") && !lower.startsWith("https://")) return false
        val path = lower.substringBefore('?')
        return path.endsWith(".mp4") || path.endsWith(".mkv") || path.endsWith(".webm") ||
            path.endsWith(".m3u8") || path.endsWith(".mpd") || path.endsWith(".ts") ||
            path.endsWith(".m4a") || path.endsWith(".mp3") || path.endsWith(".aac") ||
            path.endsWith(".flac") || path.endsWith(".ogg") || path.endsWith(".mov") ||
            path.endsWith(".zip") || path.endsWith(".rar") || path.endsWith(".7z") ||
            path.endsWith(".apk") || path.endsWith(".pdf") ||
            lower.contains(".m3u8?") || lower.contains(".mp4?") || lower.contains(".mpd?")
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadUrl" -> {
                val url = call.argument<String>("url").orEmpty()
                if (url.isNotBlank()) webView.loadUrl(url)
                result.success(null)
            }
            "reload" -> {
                webView.reload()
                result.success(null)
            }
            "goBack" -> {
                if (webView.canGoBack()) webView.goBack()
                result.success(webView.canGoBack())
            }
            "canGoBack" -> result.success(webView.canGoBack())
            "goForward" -> {
                if (webView.canGoForward()) webView.goForward()
                result.success(webView.canGoForward())
            }
            "setAdBlock" -> {
                adBlockEnabled = call.argument<Boolean>("enabled") ?: true
                result.success(null)
            }
            "setDesktopMode" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                webView.settings.userAgentString = if (enabled) {
                    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
                } else {
                    defaultUserAgent
                }
                webView.settings.useWideViewPort = true
                webView.settings.loadWithOverviewMode = true
                webView.reload()
                result.success(null)
            }
            "clearData" -> {
                webView.clearCache(true)
                webView.clearHistory()
                webView.clearFormData()
                WebStorage.getInstance().deleteAllData()
                CookieManager.getInstance().removeAllCookies(null)
                CookieManager.getInstance().flush()
                result.success(null)
            }
            "getCookies" -> {
                val url = call.argument<String>("url") ?: currentPageUrl
                result.success(CookieManager.getInstance().getCookie(url).orEmpty())
            }
            else -> result.notImplemented()
        }
    }

    override fun getView(): View = webView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        webView.stopLoading()
        webView.destroy()
    }
}

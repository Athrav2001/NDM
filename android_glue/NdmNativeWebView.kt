package com.neo.ndm

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.Message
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
import org.json.JSONArray
import org.json.JSONTokener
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
    private val youtubeAdCleanerScript = """
        (function() {
          if (window.__ndmYtAdCleaner) return;
          window.__ndmYtAdCleaner = true;
          const style = document.createElement('style');
          style.textContent = [
            'ytd-display-ad-renderer', 'ytd-promoted-sparkles-web-renderer',
            'ytd-companion-slot-renderer', 'ytd-ad-slot-renderer',
            'ytm-promoted-sparkles-web-renderer', 'ytm-companion-slot-renderer',
            'ytm-promoted-video-renderer', 'ad-slot-renderer',
            '.ytp-ad-overlay-container', '.ytp-ad-message-container',
            '#player-ads', '.video-ads'
          ].join(',') + '{display:none!important;}';
          (document.head || document.documentElement).appendChild(style);
          setInterval(function() {
            if (document.hidden) return;
            const skip = document.querySelector(
              '.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button'
            );
            if (skip) skip.click();
          }, 1200);
        })();
    """.trimIndent()

    init {
        channel.setMethodCallHandler(this)
        val settings = webView.settings
        defaultUserAgent = settings.userAgentString
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.databaseEnabled = true
        settings.userAgentString =
            (params["userAgent"] as? String)?.takeIf { it.isNotBlank() } ?: defaultUserAgent
        settings.mediaPlaybackRequiresUserGesture = false
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        settings.useWideViewPort = true
        settings.loadWithOverviewMode = true
        settings.textZoom = 100
        settings.builtInZoomControls = true
        settings.displayZoomControls = false
        settings.setSupportMultipleWindows(true)
        settings.javaScriptCanOpenWindowsAutomatically = true
        settings.offscreenPreRaster = true
        webView.setLayerType(View.LAYER_TYPE_HARDWARE, null)
        CookieManager.getInstance().setAcceptCookie(true)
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
        if (incognito) settings.cacheMode = WebSettings.LOAD_NO_CACHE
        CookieManager.getInstance().setAcceptThirdPartyCookies(webView, false)

        webView.webChromeClient = object : WebChromeClient() {
            override fun onCreateWindow(
                view: WebView?,
                isDialog: Boolean,
                isUserGesture: Boolean,
                resultMsg: Message?,
            ): Boolean {
                val source = view ?: return false
                val message = resultMsg ?: return false
                if (!isUserGesture) return false
                val transport = message.obj as? WebView.WebViewTransport ?: return false
                val popup = WebView(source.context)
                popup.settings.javaScriptEnabled = true
                popup.settings.javaScriptCanOpenWindowsAutomatically = false
                popup.webViewClient = object : WebViewClient() {
                    private var delivered = false

                    override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                        val target = url.orEmpty()
                        if (delivered ||
                            (!target.startsWith("http://") && !target.startsWith("https://"))
                        ) return
                        delivered = true
                        mainHandler.post {
                            channel.invokeMethod("onOpenWindow", mapOf("url" to target))
                        }
                        mainHandler.post {
                            runCatching { view?.stopLoading() }
                            runCatching { view?.destroy() }
                        }
                    }
                }
                transport.webView = popup
                message.sendToTarget()
                return true
            }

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
            override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) {
                super.doUpdateVisitedHistory(view, url, isReload)
                val updatedUrl = url.orEmpty()
                if (updatedUrl.isBlank()) return
                currentPageUrl = updatedUrl
                mainHandler.post {
                    channel.invokeMethod("onUrlChanged", mapOf("url" to updatedUrl))
                }
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val url = request.url.toString()
                val scheme = request.url.scheme?.lowercase(Locale.US) ?: return true
                if (scheme == "http" || scheme == "https") return false
                if (scheme !in setOf("tel", "sms", "mailto")) return true
                return runCatching {
                    view.context.startActivity(Intent(Intent.ACTION_VIEW, request.url))
                    true
                }.getOrDefault(true)
            }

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
                injectYoutubeAdCleanerIfNeeded(view)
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
                if (adBlockEnabled &&
                    !isCriticalBrowsingRequest(url, currentPageUrl) &&
                    NativeEngineBridge.nativeAdBlockShouldBlockEx(url, currentPageUrl, req.isForMainFrame)
                ) {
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

    private fun injectYoutubeAdCleanerIfNeeded(view: WebView?) {
        if (!adBlockEnabled || view == null) return
        val host = runCatching { Uri.parse(view.url ?: currentPageUrl).host.orEmpty().lowercase(Locale.US) }
            .getOrDefault("")
        if (host == "youtube.com" || host.endsWith(".youtube.com") ||
            host == "youtu.be" || host.endsWith(".youtu.be")
        ) {
            view.evaluateJavascript(youtubeAdCleanerScript, null)
        }
    }

    /** Keep the Google/YouTube page and its media dependencies usable when list filters match them. */
    private fun isCriticalBrowsingRequest(requestUrl: String, pageUrl: String): Boolean {
        val requestHost = runCatching { Uri.parse(requestUrl).host.orEmpty().lowercase(Locale.US) }
            .getOrDefault("")
        val pageHost = runCatching { Uri.parse(pageUrl).host.orEmpty().lowercase(Locale.US) }
            .getOrDefault("")
        val fromGoogle = isGoogleDomain(pageHost)
        val fromYouTube = isHostOrSubdomain(pageHost, "youtube.com") ||
            isHostOrSubdomain(pageHost, "youtu.be")
        if (!fromGoogle && !fromYouTube) return false
        return isGoogleDomain(requestHost) ||
            isHostOrSubdomain(requestHost, "gstatic.com") ||
            isHostOrSubdomain(requestHost, "googleapis.com") ||
            isHostOrSubdomain(requestHost, "youtube.com") ||
            isHostOrSubdomain(requestHost, "youtu.be") ||
            isHostOrSubdomain(requestHost, "googlevideo.com") ||
            isHostOrSubdomain(requestHost, "ytimg.com") ||
            isHostOrSubdomain(requestHost, "ggpht.com")
    }

    private fun isHostOrSubdomain(host: String, domain: String): Boolean =
        host == domain || host.endsWith(".$domain")

    private fun isGoogleDomain(host: String): Boolean =
        GOOGLE_DOMAIN_REGEX.matches(host)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadUrl" -> {
                val url = call.argument<String>("url").orEmpty()
                if (url.isNotBlank()) webView.loadUrl(url)
                result.success(null)
            }
            "setCurrentUrl" -> {
                currentPageUrl = call.argument<String>("url").orEmpty()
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
                injectYoutubeAdCleanerIfNeeded(webView)
                result.success(null)
            }
            "setUserAgent" -> {
                val userAgent = call.argument<String>("userAgent").orEmpty()
                webView.settings.userAgentString = userAgent.ifBlank { defaultUserAgent }
                if (call.argument<Boolean>("reload") == true && currentPageUrl.isNotBlank()) {
                    webView.reload()
                }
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
            "getVideoMetadata" -> {
                val script = """
                    (function() {
                      return JSON.stringify(Array.from(document.querySelectorAll('video'))
                        .map(function(video) {
                          return {
                            url: video.currentSrc || video.src || '',
                            duration: Number.isFinite(video.duration) ? video.duration : 0,
                            playing: !video.paused && !video.ended
                          };
                        })
                        .filter(function(video) { return video.duration > 0; }));
                    })()
                """.trimIndent()
                webView.evaluateJavascript(script) { encoded ->
                    val decoded = runCatching {
                        JSONTokener(encoded ?: "\"[]\"").nextValue() as? String
                    }.getOrNull().orEmpty()
                    val videos = runCatching { JSONArray(decoded) }.getOrNull()
                    val metadata = if (videos == null) {
                        emptyList()
                    } else {
                        (0 until videos.length()).mapNotNull { index ->
                            val video = videos.optJSONObject(index) ?: return@mapNotNull null
                            val duration = video.optDouble("duration", 0.0)
                            if (!duration.isFinite() || duration <= 0.0) return@mapNotNull null
                            mapOf(
                                "url" to video.optString("url", ""),
                                "duration" to duration,
                                "playing" to video.optBoolean("playing", false),
                            )
                        }
                    }
                    result.success(metadata)
                }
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

    private companion object {
        val GOOGLE_DOMAIN_REGEX = Regex("""^(?:[a-z0-9-]+\.)*google\.[a-z]{2,3}(?:\.[a-z]{2})?$""")
    }
}

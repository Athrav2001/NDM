package com.neo.ndm

import android.content.Context
import android.webkit.CookieManager
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONObject
import java.io.File
import java.net.URL
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Full OG parity port of YtDlpLinkExtractor.kt:
 * - CookieManager -> Netscape cookie temp file (deleted in finally)
 * - YouTube public-first extraction with automatic cookie fallback retry
 * - 75s watchdog timer cancelling hung processes
 * - Auto-repair on corrupted zip / ZipImportError
 * - Best compatible audio auto-pairing for video-only formats (1080p/4K MP4/WebM)
 * - H.264 + AAC MP4 ranking (MX Player HW+ friendly)
 * - Proper Referer / User-Agent / same-origin Cookie header merging
 */
object YtDlpBridge {
    private val executor = Executors.newSingleThreadExecutor()
    private val scheduler = Executors.newSingleThreadScheduledExecutor()
    @Volatile
    private var initialized = false
    @Volatile
    private var updateCheckedThisSession = false
    private const val ACTIVE_PROCESS_ID = "ndm_ytdlp_extract"
    private const val TOTAL_EXTRACT_DEADLINE_MS = 75_000L
    private const val UPDATE_PREFS = "ndm_ytdlp_runtime"
    private const val UPDATE_KEY = "last_update_ms"
    private const val UPDATE_INTERVAL_MS = 24L * 60L * 60L * 1000L

    private data class AudioCandidate(
        val url: String,
        val ext: String,
        val acodec: String,
        val bitrateScore: Double,
        val sizeBytes: Long,
        val headers: Map<String, String>,
        val formatId: String,
    )

    fun cancel() {
        cancelDownload(ACTIVE_PROCESS_ID)
    }

    fun cancelDownload(processId: String) {
        try {
            YoutubeDL.getInstance().destroyProcessById(processId)
        } catch (_: Exception) {
        }
    }

    fun extractFormatsAsync(
        context: Context,
        pageUrl: String,
        userAgent: String?,
        onSuccess: (List<Map<String, Any>>) -> Unit,
        onError: (String) -> Unit,
    ) {
        executor.execute {
            val appCtx = context.applicationContext
            val isYt = isYouTubeUrl(pageUrl)
            val cookieHeader = runCatching {
                CookieManager.getInstance().getCookie(pageUrl)
            }.getOrNull()
            val cookieFile = writeTempNetscapeCookieFile(appCtx, pageUrl, cookieHeader)
            val timedOut = AtomicBoolean(false)
            val deadlineMs = System.currentTimeMillis() + TOTAL_EXTRACT_DEADLINE_MS
            val watchdog: ScheduledFuture<*> = scheduler.schedule({
                timedOut.set(true)
                cancel()
            }, TOTAL_EXTRACT_DEADLINE_MS, TimeUnit.MILLISECONDS)

            try {
                prepareEngine(appCtx)

                fun executeOnce(useCookies: Boolean): Pair<String, String> {
                    if (timedOut.get() || System.currentTimeMillis() >= deadlineMs) {
                        timedOut.set(true)
                        cancel()
                        throw IllegalStateException("yt-dlp timed out after ${TOTAL_EXTRACT_DEADLINE_MS / 1000}s")
                    }
                    val request = YoutubeDLRequest(pageUrl).apply {
                        addOption("--no-playlist")
                        addOption("--no-download")
                        addOption("--dump-single-json")
                        addOption("--no-check-formats")
                        addOption("--no-write-subs")
                        addOption("--no-write-auto-subs")
                        addOption("--no-write-thumbnail")
                        addOption("--no-write-comments")
                        addOption("--socket-timeout", "12")
                        if (isYt) {
                            addOption("--extractor-args", "youtube:skip=translated_subs")
                        } else if (!userAgent.isNullOrBlank()) {
                            addOption("--user-agent", userAgent)
                        }
                        if (useCookies && cookieFile != null) {
                            addOption("--cookies", cookieFile.absolutePath)
                        }
                    }
                    val resp = YoutubeDL.getInstance().execute(request, ACTIVE_PROCESS_ID, null)
                    return (resp.out?.trim().orEmpty()) to (resp.err?.trim().orEmpty())
                }

                fun runWithAutoRepair(useCookies: Boolean): Pair<String, String> {
                    return try {
                        executeOnce(useCookies)
                    } catch (e: Exception) {
                        if (timedOut.get()) throw e
                        val msg = e.message.orEmpty()
                        if ("ZipImportError" in msg || "bad local file header" in msg) {
                            repairCorruptedBinary(appCtx)
                            initialized = true
                            executeOnce(useCookies)
                        } else {
                            throw e
                        }
                    }
                }

                // OG fast path: public first for YouTube, cookies first for other sites
                var usedCookies = !isYt && cookieFile != null
                var (rawJson, stderr) = runWithAutoRepair(usedCookies)
                if (rawJson.isEmpty() && ("ZipImportError" in stderr || "bad local file header" in stderr)) {
                    repairCorruptedBinary(appCtx)
                    initialized = true
                    val retry = executeOnce(usedCookies)
                    rawJson = retry.first
                    stderr = retry.second
                }

                var parsed = if (rawJson.isNotEmpty()) {
                    runCatching {
                        mapJsonToResults(rawJson, pageUrl, userAgent, cookieHeader, usedCookies)
                    }.getOrDefault(emptyList())
                } else emptyList()

                // OG fallback: if YouTube public failed & cookies exist, retry with cookies
                if (parsed.isEmpty() && isYt && cookieFile != null && !timedOut.get() && System.currentTimeMillis() < deadlineMs) {
                    usedCookies = true
                    val retry = runWithAutoRepair(true)
                    rawJson = retry.first
                    stderr = retry.second
                    if (rawJson.isNotEmpty()) {
                        parsed = runCatching {
                            mapJsonToResults(rawJson, pageUrl, userAgent, cookieHeader, usedCookies)
                        }.getOrDefault(emptyList())
                    }
                }

                if (parsed.isEmpty()) {
                    val useful = pickUsefulStderr(stderr)
                    onError(useful.ifBlank { "No downloadable media links found by yt-dlp." })
                    return@execute
                }
                val infoJsonPath = savePrivateInfoJson(appCtx, rawJson)
                onSuccess(
                    parsed.map { item ->
                        if (infoJsonPath == null) item else item + ("infoJsonPath" to infoJsonPath)
                    }
                )
            } catch (e: Exception) {
                onError(e.message?.takeIf { it.isNotBlank() } ?: "yt-dlp extraction failed")
            } finally {
                watchdog.cancel(false)
                runCatching { cookieFile?.delete() }
            }
        }
    }

    private fun repairCorruptedBinary(context: Context) {
        val appContext = context.applicationContext
        val dir = File(appContext.noBackupFilesDir, "youtubedl-android/yt-dlp")
        runCatching {
            if (dir.exists()) dir.deleteRecursively()
        }
        runCatching {
            appContext.getSharedPreferences(UPDATE_PREFS, Context.MODE_PRIVATE)
                .edit()
                .remove(UPDATE_KEY)
                .apply()
        }
        initialized = false
        updateCheckedThisSession = false
        YoutubeDL.getInstance().init(appContext)
        initialized = true
    }

    private fun savePrivateInfoJson(context: Context, rawJson: String): String? = runCatching {
        // Context cache keeps yt-dlp metadata private and available to the paired download.
        val cacheDir = File(context.cacheDir, "ytdlp_info")
        if (!cacheDir.exists()) cacheDir.mkdirs()
        val file = File.createTempFile("ndm_info_", ".json", cacheDir)
        file.setReadable(false, false)
        file.setWritable(false, false)
        file.setReadable(true, true)
        file.setWritable(true, true)
        file.writeText(rawJson)
        file.absolutePath
    }.getOrNull()

    /** Mirrors OG YtDlpRuntime: keep the bundled yt-dlp current at most once per 24 hours. */
    private fun prepareEngine(context: Context) {
        if (!initialized) {
            YoutubeDL.getInstance().init(context)
            initialized = true
        }
        if (updateCheckedThisSession) return
        synchronized(this) {
            if (updateCheckedThisSession) return
            val prefs = context.getSharedPreferences(UPDATE_PREFS, Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            val lastUpdate = prefs.getLong(UPDATE_KEY, 0L)
            if (lastUpdate > 0L && now - lastUpdate < UPDATE_INTERVAL_MS) {
                updateCheckedThisSession = true
                return
            }
            updateCheckedThisSession = true
            val status = runCatching {
                YoutubeDL.getInstance().updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)
            }.getOrNull()
            if (status != null) {
                prefs.edit().putLong(UPDATE_KEY, now).apply()
            }
        }
    }

    private fun writeTempNetscapeCookieFile(
        context: Context,
        pageUrl: String,
        cookieHeader: String?,
    ): File? {
        if (cookieHeader.isNullOrBlank()) return null
        return runCatching {
            val parsed = URL(pageUrl)
            val rawHost = parsed.host?.takeIf { it.isNotBlank() }?.lowercase(Locale.US)
                ?: return@runCatching null
            val secure = parsed.protocol.equals("https", ignoreCase = true)
            val isYouTube = rawHost == "youtube.com" || rawHost.endsWith(".youtube.com") ||
                rawHost == "youtu.be" || rawHost.endsWith(".youtu.be")
            val domain = if (isYouTube) ".youtube.com" else rawHost
            val includeSubdomains = if (domain.startsWith(".")) "TRUE" else "FALSE"
            val file = File.createTempFile("ndm_ck_", ".txt", context.cacheDir)
            file.setReadable(false, false)
            file.setWritable(false, false)
            file.setReadable(true, true)
            file.setWritable(true, true)
            val lines = buildList {
                add("# Netscape HTTP Cookie File")
                cookieHeader.split(';').forEach { pair ->
                    val idx = pair.indexOf('=')
                    if (idx <= 0) return@forEach
                    val name = pair.substring(0, idx).trim()
                    val value = pair.substring(idx + 1).trim()
                    if (name.isNotEmpty() &&
                        name.none { it == '\r' || it == '\n' || it == '\t' || it == ' ' } &&
                        value.none { it == '\r' || it == '\n' || it == '\t' }
                    ) {
                        add("$domain\t$includeSubdomains\t/\t${if (secure) "TRUE" else "FALSE"}\t0\t$name\t$value")
                    }
                }
            }
            if (lines.size <= 1) {
                file.delete()
                return@runCatching null
            }
            file.writeText(lines.joinToString("\n", postfix = "\n"))
            file
        }.getOrNull()
    }

    private fun mapJsonToResults(
        rawJson: String,
        pageUrl: String,
        fallbackUserAgent: String?,
        fallbackCookie: String?,
        usedCookies: Boolean,
    ): List<Map<String, Any>> {
        val rootObj = JSONObject(rawJson)
        val info = if (rootObj.has("formats") || rootObj.optString("url", "").isNotEmpty()) {
            rootObj
        } else {
            val entries = rootObj.optJSONArray("entries")
            if (entries != null && entries.length() > 0) entries.optJSONObject(0) ?: rootObj else rootObj
        }

        val rawTitle = info.optString("title", info.optString("fulltitle", "video"))
        val title = sanitizeTitle(rawTitle).ifBlank { "video" }
        val duration = info.optDouble("duration", 0.0).takeIf { !it.isNaN() && it > 0.0 } ?: 0.0
        val rootHeaders = jsonToStringMap(info.optJSONObject("http_headers"))
        val formats = info.optJSONArray("formats")

        val audioPool = ArrayList<AudioCandidate>()
        if (formats != null) {
            for (i in 0 until formats.length()) {
                val f = formats.optJSONObject(i) ?: continue
                val url = f.optString("url", "")
                if (!isHttpUrl(url)) continue
                val ext = f.optString("ext", "").lowercase(Locale.US)
                if (ext == "mhtml" || ext == "json3" || ext == "vtt" || ext == "srt") continue
                val protocol = f.optString("protocol", "").lowercase(Locale.US)
                if ("m3u8" in protocol || url.lowercase(Locale.US).contains(".m3u8")) continue
                val vcodec = f.optString("vcodec", "none").lowercase(Locale.US)
                val acodec = f.optString("acodec", "none").lowercase(Locale.US)
                val hasVideo = vcodec.isNotEmpty() && vcodec != "none"
                val hasAudio = acodec.isNotEmpty() && acodec != "none"
                if (hasVideo || !hasAudio) continue
                val abr = f.optDouble("abr", f.optDouble("tbr", 0.0)).let { if (it.isNaN()) 0.0 else it }
                val size = pickSizeBytes(f, abr, duration)
                audioPool.add(
                    AudioCandidate(
                        url = url,
                        ext = ext.ifBlank { "m4a" },
                        acodec = acodec,
                        bitrateScore = abr,
                        sizeBytes = size,
                        headers = mergeHeaders(
                            jsonToStringMap(f.optJSONObject("http_headers")).ifEmpty { rootHeaders },
                            pageUrl,
                            url,
                            fallbackUserAgent,
                            fallbackCookie,
                        ),
                        formatId = f.optString("format_id", ""),
                    )
                )
            }
        }

        val seenUrls = LinkedHashSet<String>()
        val items = ArrayList<Pair<Int, Map<String, Any>>>()

        if (formats != null) {
            for (i in 0 until formats.length()) {
                val f = formats.optJSONObject(i) ?: continue
                val directUrl = f.optString("url", "").ifBlank { f.optString("manifest_url", "") }
                if (!isHttpUrl(directUrl)) continue
                val ext = f.optString("ext", "").lowercase(Locale.US)
                if (ext == "mhtml" || ext == "json3" || ext == "vtt" || ext == "srt") continue
                if (!seenUrls.add(directUrl)) continue

                val vcodecRaw = f.optString("vcodec", "")
                val acodecRaw = f.optString("acodec", "")
                val vcodec = vcodecRaw.lowercase(Locale.US)
                val acodec = acodecRaw.lowercase(Locale.US)
                val hasVideo = if (vcodecRaw.isEmpty() && acodecRaw.isEmpty()) f.optInt("height", 0) > 0 else (vcodec != "none" && vcodec.isNotEmpty())
                val hasAudio = if (vcodecRaw.isEmpty() && acodecRaw.isEmpty()) true else (acodec != "none" && acodec.isNotEmpty())
                if (!hasVideo && !hasAudio) continue

                val protocol = f.optString("protocol", "").lowercase(Locale.US)
                val isStream = "m3u8" in protocol || directUrl.lowercase(Locale.US).contains(".m3u8")
                val height = f.optInt("height", 0)

                val paired = if (hasVideo && !hasAudio && !isStream) {
                    pickBestAudioForVideo(ext, vcodec, audioPool)
                } else null
                if (hasVideo && !hasAudio && !isStream && paired == null) continue

                val fps = f.optInt("fps", 0)
                val width = f.optInt("width", 0)
                val abr = f.optInt("abr", f.optInt("tbr", 0))
                val quality = when {
                    hasVideo && width > 0 && height > 0 -> "${width}×${height}${if (fps >= 50) " · ${fps}fps" else ""}"
                    hasVideo && fps >= 50 -> "${height}p$fps"
                    hasVideo && height > 0 -> "${height}p"
                    hasAudio && abr > 0 -> "${abr} kbps"
                    hasAudio -> "Audio"
                    else -> "Best"
                }
                val tbr = f.optDouble("tbr", 0.0).let { if (it.isNaN()) 0.0 else it }
                val vSize = pickSizeBytes(f, tbr, duration)
                val totalSize = vSize + (paired?.sizeBytes ?: 0L)

                val displayFmt = when {
                    isStream -> "HLS"
                    ext.isNotBlank() -> ext.uppercase(Locale.US)
                    else -> "MEDIA"
                }
                val group = when {
                    isStream -> "Streams"
                    hasVideo -> "Video"
                    else -> "Audio"
                }
                val effectiveAcodec = if (hasAudio) acodec else (paired?.acodec.orEmpty())
                val codecRank = mxHwPlusCodecRank(displayFmt, vcodec, effectiveAcodec)
                val qualityScore = if (hasVideo) height else abr
                val rank = (if (hasVideo) 1_000_000 else 0) + qualityScore * 10 + codecRank

                val mergedHeaders = mergeHeaders(
                    jsonToStringMap(f.optJSONObject("http_headers")).ifEmpty { rootHeaders },
                    pageUrl,
                    directUrl,
                    fallbackUserAgent,
                    fallbackCookie,
                )
                val headersText = mergedHeaders.entries.joinToString("\n") { "${it.key}: ${it.value}" }
                val pairedHeadersText = paired?.headers?.entries?.joinToString("\n") { "${it.key}: ${it.value}" }.orEmpty()

                val map = HashMap<String, Any>()
                map["title"] = "$title [$quality]"
                map["group"] = group
                map["format"] = displayFmt
                map["quality"] = quality
                map["codec"] = listOf(vcodec, effectiveAcodec).filter { it.isNotEmpty() && it != "none" }.joinToString(" / ")
                map["sizeBytes"] = totalSize
                map["duration"] = duration
                map["partsCount"] = f.optJSONArray("fragments")?.length() ?: 0
                map["url"] = directUrl
                map["pageUrl"] = pageUrl
                map["formatId"] = f.optString("format_id", "")
                map["headers"] = headersText
                map["hasVideo"] = hasVideo
                map["hasAudio"] = hasAudio || paired != null
                map["autoMerge"] = isStream || paired != null
                map["usedCookies"] = usedCookies
                if (paired != null) {
                    map["pairedAudioUrl"] = paired.url
                    map["pairedAudioExt"] = paired.ext
                    map["pairedAudioHeaders"] = pairedHeadersText
                    map["pairedAudioFormatId"] = paired.formatId
                }
                items.add(rank to map)
            }
        }

        if (items.isEmpty()) {
            val singleUrl = info.optString("url", "")
            if (isHttpUrl(singleUrl)) {
                val ext = info.optString("ext", "mp4").uppercase(Locale.US)
                val isStream = singleUrl.lowercase(Locale.US).contains(".m3u8")
                val height = info.optInt("height", 0)
                val size = pickSizeBytes(info, 0.0, duration)
                val headers = mergeHeaders(rootHeaders, pageUrl, singleUrl, fallbackUserAgent, fallbackCookie)
                items.add(
                    1_000_000 to mapOf(
                        "title" to title,
                        "group" to if (isStream) "Streams" else "Video",
                        "format" to if (isStream) "HLS" else ext,
                        "quality" to if (height > 0) "${height}p" else "Best",
                        "codec" to ext,
                        "sizeBytes" to size,
                        "duration" to duration,
                        "url" to singleUrl,
                        "pageUrl" to pageUrl,
                        "formatId" to info.optString("format_id", ""),
                        "headers" to headers.entries.joinToString("\n") { "${it.key}: ${it.value}" },
                        "hasVideo" to true,
                        "hasAudio" to true,
                        "autoMerge" to isStream,
                        "usedCookies" to usedCookies,
                    )
                )
            }
        }

        return items.sortedByDescending { it.first }.map { it.second }
    }

    private fun pickBestAudioForVideo(
        videoExt: String,
        videoCodec: String,
        pool: List<AudioCandidate>,
    ): AudioCandidate? {
        if (pool.isEmpty()) return null
        val isMp4 = videoExt == "mp4" || videoExt == "m4v" || videoCodec.startsWith("avc") ||
            videoCodec.startsWith("hvc") || videoCodec.startsWith("hev") || videoCodec.startsWith("av01")
        val isWebm = videoExt == "webm" || videoCodec.startsWith("vp8") || videoCodec.startsWith("vp9")
        val preferred = when {
            isMp4 -> pool.filter { it.acodec.startsWith("mp4a") || it.acodec.startsWith("aac") }
                .ifEmpty { pool.filter { it.ext == "m4a" || it.ext == "aac" } }
            isWebm -> pool.filter { it.ext == "webm" || it.ext == "opus" || it.acodec.startsWith("opus") }
            else -> emptyList()
        }
        return (preferred.ifEmpty { pool }).maxByOrNull { it.bitrateScore }
    }

    private fun isContainerCompatible(videoExt: String, audioExt: String, audioCodec: String): Boolean {
        return when (videoExt) {
            "mp4", "m4v" -> audioExt == "m4a" || audioExt == "aac" || audioCodec.startsWith("mp4a")
            "webm" -> audioExt == "webm" || audioExt == "opus" || audioCodec.startsWith("opus") || audioCodec.startsWith("vorbis")
            else -> false
        }
    }

    private fun mxHwPlusCodecRank(fmt: String, vcodec: String, acodec: String): Int {
        val isH264 = vcodec.startsWith("avc") || vcodec.startsWith("h264")
        val isAac = acodec.startsWith("mp4a") || acodec.startsWith("aac")
        return when {
            fmt == "MP4" && isH264 && isAac -> 4
            fmt == "MP4" && isH264 -> 3
            fmt == "MP4" && isAac -> 2
            fmt == "MP4" -> 1
            else -> 0
        }
    }

    private fun pickSizeBytes(f: JSONObject, kbps: Double, duration: Double): Long {
        val fs = f.optLong("filesize", 0L)
        if (fs > 0L) return fs
        val approx = f.optLong("filesize_approx", 0L)
        if (approx > 0L) return approx
        if (kbps > 0.0 && duration > 0.0) {
            return ((kbps * 1000.0 / 8.0) * duration).toLong().coerceAtLeast(0L)
        }
        return 0L
    }

    private fun mergeHeaders(
        base: Map<String, String>,
        pageUrl: String,
        targetUrl: String,
        fallbackUa: String?,
        fallbackCookie: String?,
    ): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        base.forEach { (k, v) ->
            if (k.isNotBlank() && v.isNotBlank() && !k.equals("Range", ignoreCase = true)) {
                out[k] = v
            }
        }
        if (out.keys.none { it.equals("Referer", ignoreCase = true) }) {
            out["Referer"] = pageUrl
        }
        if (!isYouTubeUrl(pageUrl) && !fallbackUa.isNullOrBlank() && out.keys.none { it.equals("User-Agent", ignoreCase = true) }) {
            out["User-Agent"] = fallbackUa
        }
        if (!fallbackCookie.isNullOrBlank() && isSameOrigin(pageUrl, targetUrl) && out.keys.none { it.equals("Cookie", ignoreCase = true) }) {
            out["Cookie"] = fallbackCookie
        }
        return out
    }

    private fun jsonToStringMap(obj: JSONObject?): Map<String, String> {
        if (obj == null) return emptyMap()
        val map = LinkedHashMap<String, String>()
        val it = obj.keys()
        while (it.hasNext()) {
            val k = it.next()
            val v = obj.optString(k, "")
            if (k.isNotBlank() && v.isNotBlank()) map[k] = v
        }
        return map
    }

    private fun isHttpUrl(url: String): Boolean = url.startsWith("http://") || url.startsWith("https://")

    private fun isYouTubeUrl(url: String): Boolean {
        val host = runCatching { URL(url).host.orEmpty().lowercase(Locale.US) }.getOrDefault("")
        return host == "youtube.com" || host.endsWith(".youtube.com") || host == "youtu.be" || host.endsWith(".youtu.be")
    }

    private fun isSameOrigin(a: String, b: String): Boolean = runCatching {
        val ua = URL(a)
        val ub = URL(b)
        val pa = if (ua.port > 0) ua.port else ua.defaultPort
        val pb = if (ub.port > 0) ub.port else ub.defaultPort
        ua.protocol.equals(ub.protocol, true) && ua.host.equals(ub.host, true) && pa == pb
    }.getOrDefault(false)

    private fun sanitizeTitle(raw: String): String =
        raw.replace(Regex("[/\\\\:*?\"<>|\\u0000-\\u001F]"), " ").replace(Regex("\\s+"), " ").trim().take(80)

    private fun pickUsefulStderr(stderr: String): String {
        val lines = stderr.lineSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() && "ffmpeg-location" !in it }
            .toList()
        return (lines.lastOrNull { it.contains("ERROR:", ignoreCase = true) } ?: lines.lastOrNull())?.take(160).orEmpty()
    }

    private fun isHttp403Failure(text: String): Boolean =
        listOf("HTTP Error 403", "403: Forbidden", "403 Forbidden")
            .any { it in text }

    /**
     * Exact port of OG AndroidYtDlpFallbackHandler.kt:
     * Downloads media directly via bundled yt-dlp when direct HTTP fails (403 / YouTube / protected CDN).
     */
    fun downloadToFileAsync(
        context: Context,
        pageUrl: String,
        outputPath: String,
        userAgent: String?,
        headersRaw: String,
        formatId: String?,
        infoJsonPath: String?,
        preferCookies: Boolean,
        processId: String,
        onProgress: (Float, String) -> Unit,
        onSuccess: (String) -> Unit,
        onError: (String) -> Unit,
    ) {
        executor.execute {
            val appCtx = context.applicationContext
            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            val isYt = isYouTubeUrl(pageUrl)
            val infoJsonFile = infoJsonPath
                ?.takeIf { it.isNotBlank() }
                ?.let(::File)
                ?.takeIf { it.exists() && it.isFile && it.length() > 0L }
            val cookieHeader = runCatching {
                CookieManager.getInstance().getCookie(pageUrl)
            }.getOrNull()
            val cookieFromHeaders = headersRaw.lineSequence()
                .mapNotNull { line ->
                    val colon = line.indexOf(':')
                    if (colon <= 0 || !line.substring(0, colon).trim().equals("Cookie", true)) null
                    else line.substring(colon + 1).trim().takeIf { it.isNotEmpty() }
                }
                .firstOrNull()
            val effectiveCookieHeader = cookieHeader?.takeIf { it.isNotBlank() } ?: cookieFromHeaders
            val cookieFile = writeTempNetscapeCookieFile(appCtx, pageUrl, effectiveCookieHeader)

            try {
                prepareEngine(appCtx)

                fun runOnce(
                    useCookies: Boolean,
                    useInfoJson: Boolean,
                ): com.yausername.youtubedl_android.YoutubeDLResponse {
                    val req = if (useInfoJson && infoJsonFile != null) {
                        YoutubeDLRequest(emptyList())
                    } else {
                        YoutubeDLRequest(pageUrl)
                    }.apply {
                        addOption("--no-playlist")
                        addOption("--newline")
                        addOption("--continue")
                        addOption("--no-mtime")
                        addOption("--retries", "3")
                        addOption("--fragment-retries", "3")
                        addOption("--socket-timeout", "15")
                        addOption("--http-chunk-size", "10M")
                        if (useInfoJson && infoJsonFile != null) {
                            addOption("--load-info-json", infoJsonFile.absolutePath)
                        }
                        addOption("-f", formatId?.takeIf { it.isNotBlank() }
                            ?: "bestvideo[ext=mp4][height>=480][height<=1440]+bestaudio[ext=m4a]/best[ext=mp4][height>=480][height<=1440]/best[ext=mp4]/best")
                        if (isYt) {
                            addOption("--extractor-args", "youtube:skip=translated_subs")
                        } else {
                            val headers = headersRaw.lineSequence().mapNotNull { line ->
                                val colon = line.indexOf(':')
                                if (colon <= 0) null else line.substring(0, colon).trim() to line.substring(colon + 1).trim()
                            }.filter { (key, value) ->
                                key.isNotEmpty() && value.isNotEmpty() &&
                                    key.lowercase(Locale.US) !in setOf("host", "range", "cookie", "content-length") &&
                                    !key.contains('\r') && !key.contains('\n') && !value.contains('\r') && !value.contains('\n')
                            }.toList()
                            val hasUserAgent = headers.any { it.first.equals("User-Agent", ignoreCase = true) }
                            if (!userAgent.isNullOrBlank() && !hasUserAgent) addOption("--user-agent", userAgent)
                            headers.forEach { (key, value) -> addOption("--add-header", "$key:$value") }
                        }
                        if (useCookies && cookieFile != null) {
                            addOption("--cookies", cookieFile.absolutePath)
                        }
                        addOption("-o", outFile.absolutePath)
                    }
                    val startedAt = System.currentTimeMillis()
                    val lastActivity = java.util.concurrent.atomic.AtomicLong(startedAt)
                    val timeout = java.util.concurrent.atomic.AtomicReference<String?>(null)
                    val watchdog = scheduler.scheduleAtFixedRate({
                        val now = System.currentTimeMillis()
                        when {
                            now - lastActivity.get() >= 45_000L -> {
                                timeout.compareAndSet(null, "yt-dlp stalled (no progress for 45s)")
                                cancelDownload(processId)
                            }
                            now - startedAt >= 20L * 60L * 1000L -> {
                                timeout.compareAndSet(null, "yt-dlp timed out after 20 minutes")
                                cancelDownload(processId)
                            }
                        }
                    }, 5L, 5L, TimeUnit.SECONDS)
                    return try {
                        val response = YoutubeDL.getInstance().execute(req, processId) { progress, _, line ->
                            lastActivity.set(System.currentTimeMillis())
                            if (progress >= 0f && progress <= 100f) onProgress(progress, line)
                        }
                        timeout.get()?.let { throw IllegalStateException(it) }
                        response
                    } finally {
                        watchdog.cancel(false)
                    }
                }

                var useInfoJson = infoJsonFile != null
                var useCookies = cookieFile != null && (preferCookies || !isYt)
                var resp = try {
                    runOnce(useCookies, useInfoJson)
                } catch (e: Exception) {
                    val msg = e.message.orEmpty()
                    if ("ZipImportError" in msg || "bad local file header" in msg) {
                        repairCorruptedBinary(appCtx)
                        initialized = true
                        runOnce(useCookies, useInfoJson)
                    } else if ((useInfoJson || (!useCookies && cookieFile != null)) &&
                        (isHttp403Failure(msg) || "sign in" in msg.lowercase(Locale.US))
                    ) {
                        useCookies = cookieFile != null
                        useInfoJson = false
                        runOnce(useCookies, false)
                    } else {
                        throw e
                    }
                }

                val responseText = "${resp.err.orEmpty()}\n${resp.out.orEmpty()}"
                if (resp.exitCode != 0 && (useInfoJson || (!useCookies && cookieFile != null)) &&
                    (isHttp403Failure(responseText) || "sign in" in responseText.lowercase(Locale.US))
                ) {
                    useCookies = cookieFile != null
                    useInfoJson = false
                    resp = runOnce(useCookies, false)
                }

                if ((!outFile.exists() || outFile.length() == 0L) &&
                    (useInfoJson || (!useCookies && cookieFile != null))
                ) {
                    useCookies = cookieFile != null
                    useInfoJson = false
                    resp = runOnce(useCookies, false)
                }

                if (resp.exitCode != 0) {
                    val hint = pickUsefulStderr(resp.err.orEmpty())
                    onError(hint.ifBlank { "yt-dlp download failed (exit code ${resp.exitCode})" })
                    return@execute
                }
                if (!outFile.exists() || outFile.length() == 0L) {
                    val hint = pickUsefulStderr(resp.err.orEmpty())
                    onError(hint.ifBlank { "yt-dlp fallback failed (output file missing)" })
                    return@execute
                }
                onSuccess(outFile.absolutePath)
            } catch (e: Exception) {
                onError(e.message ?: "yt-dlp fallback download failed")
            } finally {
                runCatching { cookieFile?.delete() }
            }
        }
    }
}

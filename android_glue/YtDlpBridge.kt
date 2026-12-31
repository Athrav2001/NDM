package com.neo.neo_downloader_2

import android.content.Context
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONObject
import java.util.concurrent.Executors

object YtDlpBridge {
    private val executor = Executors.newSingleThreadExecutor()
    @Volatile
    private var initialized = false
    private const val ACTIVE_PROCESS_ID = "ndm_ytdlp_extract"

    fun cancel() {
        try {
            YoutubeDL.getInstance().destroyProcessById(ACTIVE_PROCESS_ID)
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
            try {
                if (!initialized) {
                    YoutubeDL.getInstance().init(context.applicationContext)
                    initialized = true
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
                    addOption("--socket-timeout", "15")
                    if (!userAgent.isNullOrBlank()) {
                        addOption("--user-agent", userAgent)
                    }
                }
                val response = YoutubeDL.getInstance().execute(request, ACTIVE_PROCESS_ID, null)
                val out = response.out?.trim().orEmpty()
                if (out.isEmpty()) {
                    onError("yt-dlp returned empty output.")
                    return@execute
                }

                val root = JSONObject(out)
                val pageTitle = root.optString("title", "video").replace(Regex("[\\\\/:*?\"<>|]"), "_").trim()
                val formats = root.optJSONArray("formats")
                val results = ArrayList<Map<String, Any>>()

                if (formats != null) {
                    for (i in 0 until formats.length()) {
                        val f = formats.optJSONObject(i) ?: continue
                        val url = f.optString("url", "")
                        if (!url.startsWith("http://") && !url.startsWith("https://")) continue

                        val ext = f.optString("ext", "mp4").uppercase()
                        val vcodec = f.optString("vcodec", "none")
                        val acodec = f.optString("acodec", "none")
                        val hasVideo = vcodec != "none" && vcodec.isNotEmpty()
                        val hasAudio = acodec != "none" && acodec.isNotEmpty()
                        if (!hasVideo && !hasAudio) continue

                        val height = f.optInt("height", 0)
                        val abr = f.optInt("abr", 0)
                        val filesize = when {
                            f.optLong("filesize", 0L) > 0L -> f.optLong("filesize", 0L)
                            f.optLong("filesize_approx", 0L) > 0L -> f.optLong("filesize_approx", 0L)
                            else -> 0L
                        }
                        val quality = when {
                            hasVideo && height > 0 -> "${height}p"
                            !hasVideo && abr > 0 -> "${abr}k"
                            else -> f.optString("format_note", "auto")
                        }
                        val group = when {
                            url.contains(".m3u8") -> "Streams"
                            hasVideo -> "Video"
                            else -> "Audio"
                        }
                        val codec = when {
                            hasVideo && hasAudio -> "$vcodec / $acodec"
                            hasVideo -> vcodec
                            else -> acodec
                        }

                        results.add(
                            mapOf(
                                "title" to if (pageTitle.isNotEmpty()) "${pageTitle}_$quality" else "media_$quality",
                                "group" to group,
                                "format" to if (url.contains(".m3u8")) "HLS" else ext,
                                "quality" to quality,
                                "codec" to codec,
                                "sizeBytes" to filesize,
                                "url" to url,
                                "hasVideo" to hasVideo,
                                "hasAudio" to hasAudio,
                                "autoMerge" to (group == "Streams"),
                            )
                        )
                    }
                }

                // Fallback to top-level direct URL if no formats array
                if (results.isEmpty()) {
                    val direct = root.optString("url", "")
                    if (direct.startsWith("http://") || direct.startsWith("https://")) {
                        val ext = root.optString("ext", "mp4").uppercase()
                        results.add(
                            mapOf(
                                "title" to pageTitle.ifEmpty { "media" },
                                "group" to "Video",
                                "format" to ext,
                                "quality" to "best",
                                "codec" to ext,
                                "sizeBytes" to 0L,
                                "url" to direct,
                                "hasVideo" to true,
                                "hasAudio" to true,
                                "autoMerge" to false,
                            )
                        )
                    }
                }

                // Reverse so highest qualities tend to appear first
                results.reverse()
                onSuccess(results)
            } catch (e: Exception) {
                onError(e.message ?: "yt-dlp extraction failed")
            }
        }
    }
}

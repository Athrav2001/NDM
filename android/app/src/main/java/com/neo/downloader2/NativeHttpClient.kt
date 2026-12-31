package com.neo.downloader2

import org.json.JSONObject
import java.io.BufferedInputStream
import java.net.HttpURLConnection
import java.net.URL

/**
 * Provides native Android TLS/proxy/redirect HTTP transport to the C++20 download engine via JNI.
 */
class NativeHttpClient {

    private fun openConnection(
        urlStr: String,
        method: String,
        headersJson: String,
        connectTimeoutMs: Int,
        readTimeoutMs: Int
    ): HttpURLConnection {
        val conn = URL(urlStr).openConnection() as HttpURLConnection
        conn.requestMethod = method
        conn.instanceFollowRedirects = true
        conn.connectTimeout = connectTimeoutMs
        conn.readTimeout = readTimeoutMs
        conn.setRequestProperty("User-Agent", "NeoDownloader2/2.0 (Android)")

        if (headersJson.isNotBlank()) {
            runCatching {
                val obj = JSONObject(headersJson)
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    conn.setRequestProperty(key, obj.optString(key, ""))
                }
            }
        }
        return conn
    }

    private fun metaToJson(conn: HttpURLConnection, statusCode: Int, error: String = ""): String {
        val acceptRanges = conn.getHeaderField("Accept-Ranges")?.lowercase() ?: ""
        val contentRange = conn.getHeaderField("Content-Range") ?: ""
        val supportsRanges = acceptRanges.contains("bytes") || contentRange.startsWith("bytes ")

        var contentLen = conn.contentLengthLong
        if (contentRange.contains("/")) {
            val totalStr = contentRange.substringAfter("/").trim()
            totalStr.toLongOrNull()?.let { contentLen = it }
        }

        return JSONObject().apply {
            put("status_code", statusCode)
            put("effective_url", conn.url?.toString() ?: "")
            put("content_length", contentLen)
            put("supports_ranges", supportsRanges)
            put("content_type", conn.contentType ?: "")
            put("content_disposition", conn.getHeaderField("Content-Disposition") ?: "")
            put("etag", conn.getHeaderField("ETag") ?: "")
            put("last_modified", conn.getHeaderField("Last-Modified") ?: "")
            put("error", error)
        }.toString()
    }

    @Suppress("unused")
    fun headJson(
        urlStr: String,
        headersJson: String,
        connectTimeoutMs: Int,
        readTimeoutMs: Int
    ): String {
        var conn: HttpURLConnection? = null
        return try {
            conn = openConnection(urlStr, "HEAD", headersJson, connectTimeoutMs, readTimeoutMs)
            val code = conn.responseCode
            if (code == 405 || code == 403 || code == 501) {
                conn.disconnect()
                conn = openConnection(urlStr, "GET", headersJson, connectTimeoutMs, readTimeoutMs)
                conn.setRequestProperty("Range", "bytes=0-0")
                val fallbackCode = conn.responseCode
                metaToJson(conn, fallbackCode)
            } else {
                metaToJson(conn, code)
            }
        } catch (t: Throwable) {
            JSONObject().apply {
                put("status_code", 0)
                put("error", t.message ?: "HEAD failed")
            }.toString()
        } finally {
            conn?.disconnect()
        }
    }

    @Suppress("unused")
    fun streamToNative(
        urlStr: String,
        headersJson: String,
        connectTimeoutMs: Int,
        readTimeoutMs: Int,
        ctxPtr: Long
    ): String {
        var conn: HttpURLConnection? = null
        return try {
            conn = openConnection(urlStr, "GET", headersJson, connectTimeoutMs, readTimeoutMs)
            val code = conn.responseCode
            if (code in 200..299) {
                BufferedInputStream(conn.inputStream, 64 * 1024).use { input ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buf)
                        if (read <= 0) break
                        if (!NativeEngine.nativeOnHttpChunk(ctxPtr, buf, read)) {
                            break
                        }
                    }
                }
            }
            metaToJson(conn, code)
        } catch (t: Throwable) {
            JSONObject().apply {
                put("status_code", 0)
                put("error", t.message ?: "Stream failed")
            }.toString()
        } finally {
            conn?.disconnect()
        }
    }
}

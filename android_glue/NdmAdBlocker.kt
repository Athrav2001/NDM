package com.neo.neo_downloader_2

import android.util.LruCache
import java.net.URI
import java.util.Locale

/**
 * Exact OG parity port of AdBlocker.kt for real native WebView shouldInterceptRequest().
 * Supports:
 * - Never blocks main frame or first-party resources
 * - Parent-domain walk on alwaysBlockedHosts & dynamic downloaded host sets
 * - Non-ad static asset skip after explicit blocklists
 * - Third-party URL ad/tracker marker check
 */
object NdmAdBlocker {
    private val cache = LruCache<String, Boolean>(2048)

    @Volatile
    private var dynamicHosts: Set<String> = emptySet()

    fun setDynamicHosts(hosts: Collection<String>) {
        dynamicHosts = hosts.map { it.trim().lowercase(Locale.US) }.filter { it.isNotEmpty() }.toHashSet()
        cache.evictAll()
    }

    fun clearCache() {
        cache.evictAll()
    }

    fun shouldBlock(requestUrl: String, pageUrl: String?, isMainFrame: Boolean): Boolean {
        if (isMainFrame) return false
        val reqHost = toHost(requestUrl) ?: return false
        val reqNoWww = reqHost.removePrefix("www.")
        val pageNoWww = pageUrl?.let(::toHost)?.removePrefix("www.")

        // Never block first-party resources
        if (pageNoWww != null && pageNoWww == reqNoWww) return false

        val cacheKey = "${pageNoWww.orEmpty()}|$reqNoWww"
        cache.get(cacheKey)?.let { if (it) return true }

        if (hostInSetOrParent(reqHost, alwaysBlockedHosts)) {
            cache.put(cacheKey, true)
            return true
        }
        if (hostInSetOrParent(reqHost, dynamicHosts)) {
            cache.put(cacheKey, true)
            return true
        }
        if (isLikelyNonAdResource(requestUrl)) {
            cache.put(cacheKey, false)
            return false
        }

        val isThirdParty = pageNoWww != null && pageNoWww != reqNoWww
        if (isThirdParty) {
            val norm = requestUrl.lowercase(Locale.US)
            if (adUrlMarkers.any { it in norm }) return true
        }
        return false
    }

    private fun isLikelyNonAdResource(url: String): Boolean {
        val path = url.substringBefore('#').substringBefore('?').lowercase(Locale.US)
        return path.endsWith(".png") || path.endsWith(".jpg") ||
            path.endsWith(".jpeg") || path.endsWith(".gif") ||
            path.endsWith(".webp") || path.endsWith(".css") ||
            path.endsWith(".woff") || path.endsWith(".woff2") ||
            path.endsWith(".ttf") || path.endsWith(".ico")
    }

    private fun toHost(url: String): String? =
        runCatching { URI(url).host?.lowercase(Locale.US) }.getOrNull()

    private fun hostInSetOrParent(host: String, hostSet: Set<String>): Boolean {
        if (hostSet.isEmpty()) return false
        var candidate = host
        while (true) {
            if (hostSet.contains(candidate)) return true
            val dot = candidate.indexOf('.')
            if (dot < 0 || dot == candidate.lastIndex) return false
            candidate = candidate.substring(dot + 1)
        }
    }

    private val alwaysBlockedHosts = setOf(
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "adservice.google.com",
        "adservice.google.co.in",
        "adsystem.amazon.com",
        "adnxs.com",
        "criteo.com",
        "taboola.com",
        "outbrain.com",
        "scorecardresearch.com",
        "googletagservices.com",
        "facebook.net",
        "appsflyer.com",
        "adjust.com",
    )

    private val adUrlMarkers = listOf(
        "/ads/",
        "adservice",
        "doubleclick",
        "googlesyndication",
        "googletagmanager",
        "google-analytics",
        "analytics",
        "tracking",
        "tracker",
        "pixel",
        "beacon",
    )
}

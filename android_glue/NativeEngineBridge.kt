package com.neo.ndm

import android.content.Context
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** Thin JNI bridge over the C++20 libndm_engine.so runtime, AdBlock Ex, and host OS hooks. */
object NativeEngineBridge {
    init {
        System.loadLibrary("ndm_engine")
    }

    external fun engineVersion(): String
    external fun shouldKeepAliveService(activeDownloads: Int, mergingCount: Int, ytdlpExtracting: Int): Boolean

    external fun nativeRegisterHost(appContext: Context)
    external fun nativeManagerInit(storageDir: String): Int
    external fun nativeManagerRecover(): Int
    external fun nativeHasRecoverableRecords(storageDir: String): Boolean
    external fun nativeManagerShutdown()
    external fun nativeManagerPause(id: Long): Int
    external fun nativeManagerResume(id: Long): Int
    external fun nativeManagerCancel(id: Long): Int

    external fun nativeAdBlockLoadRules(rulesText: String): Int
    external fun nativeAdBlockAppendRules(rulesText: String): Int
    external fun nativeAdBlockShouldBlockEx(
        requestUrl: String,
        pageUrl: String,
        isMainFrame: Boolean,
    ): Boolean

    @Suppress("unused")
    fun ffmpegRemuxSync(inputPath: String, outputPath: String): Boolean {
        val latch = CountDownLatch(1)
        val ok = AtomicBoolean(false)
        FfmpegBridge.remuxToMp4Async(inputPath, outputPath) { success ->
            ok.set(success)
            latch.countDown()
        }
        latch.await(11, TimeUnit.MINUTES)
        return ok.get()
    }

    @Suppress("unused")
    fun ffmpegMergeVASync(videoPath: String, audioPath: String, outputPath: String): Boolean {
        val latch = CountDownLatch(1)
        val ok = AtomicBoolean(false)
        val isMp4 = outputPath.lowercase().endsWith(".mp4") || outputPath.lowercase().endsWith(".m4v")
        FfmpegBridge.mergeVideoAndAudioAsync(videoPath, audioPath, outputPath, isMp4) { success ->
            ok.set(success)
            latch.countDown()
        }
        latch.await(11, TimeUnit.MINUTES)
        return ok.get()
    }

    @Suppress("unused")
    fun ytdlpDownloadSync(
        context: Context,
        pageUrl: String,
        outputPath: String,
        userAgent: String,
        downloadId: Long,
    ): String {
        val latch = CountDownLatch(1)
        val err = AtomicReference("")
        YtDlpBridge.downloadToFileAsync(
            context = context,
            pageUrl = pageUrl,
            outputPath = outputPath,
            userAgent = userAgent.takeIf { it.isNotBlank() },
            headersRaw = "",
            formatId = null,
            infoJsonPath = null,
            preferCookies = false,
            processId = "ndm_native_ytdlp_$downloadId",
            onProgress = { _, _ -> },
            onSuccess = {
                err.set("")
                latch.countDown()
            },
            onError = { message ->
                err.set(message.ifBlank { "yt-dlp fallback failed" })
                latch.countDown()
            },
        )
        latch.await(15, TimeUnit.MINUTES)
        return err.get()
    }

    @Suppress("unused")
    fun updateNotificationFromNative(
        context: Context,
        activeCount: Int,
        title: String,
        text: String,
        progress: Int,
    ) {
        if (activeCount > 0) {
            DownloadForegroundService.update(context, activeCount, title, text, progress)
        } else {
            DownloadForegroundService.stop(context)
        }
    }
}

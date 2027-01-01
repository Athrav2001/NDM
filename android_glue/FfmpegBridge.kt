package com.neo.ndm

import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.ReturnCode
import java.util.concurrent.Executors
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

object FfmpegBridge {
    private val executor = Executors.newSingleThreadExecutor()

    fun remuxToMp4Async(
        inputPath: String,
        outputPath: String,
        timeoutMinutes: Long = 10L,
        onComplete: (Boolean) -> Unit,
    ) {
        executor.execute {
            try {
                val timeoutSeconds = (timeoutMinutes.coerceAtLeast(1L) * 60L).toString()
                val args = arrayOf(
                    "-timelimit", timeoutSeconds,
                    "-y",
                    "-fflags", "+genpts+discardcorrupt",
                    "-dts_delta_threshold", "1",
                    "-i", inputPath,
                    "-map", "0:v:0?",
                    "-map", "0:a:0?",
                    "-map", "0:s:0?",
                    "-dn",
                    "-c", "copy",
                    "-avoid_negative_ts", "make_zero",
                    "-movflags", "+faststart",
                    outputPath,
                )
                val session = FFmpegKit.executeWithArguments(args)
                onComplete(ReturnCode.isSuccess(session.returnCode))
            } catch (_: Exception) {
                onComplete(false)
            }
        }
    }

    fun remuxToMp4Blocking(inputPath: String, outputPath: String, timeoutMinutes: Long): Boolean {
        val done = CountDownLatch(1)
        val succeeded = AtomicBoolean(false)
        remuxToMp4Async(inputPath, outputPath, timeoutMinutes) {
            succeeded.set(it)
            done.countDown()
        }
        return try {
            done.await(timeoutMinutes.coerceAtLeast(1L) * 60L + 10L, TimeUnit.SECONDS) && succeeded.get()
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            false
        }
    }

    fun mergeVideoAndAudioAsync(
        videoPath: String,
        audioPath: String,
        outputPath: String,
        isMp4Output: Boolean = true,
        timeoutMinutes: Long = 10L,
        onComplete: (Boolean) -> Unit,
    ) {
        executor.execute {
            try {
                val timeoutSeconds = (timeoutMinutes.coerceAtLeast(1L) * 60L).toString()
                val args = ArrayList<String>().apply {
                    add("-timelimit"); add(timeoutSeconds)
                    add("-y")
                    add("-fflags"); add("+genpts+discardcorrupt")
                    add("-dts_delta_threshold"); add("1")
                    add("-i"); add(videoPath)
                    add("-fflags"); add("+genpts+discardcorrupt")
                    add("-dts_delta_threshold"); add("1")
                    add("-i"); add(audioPath)
                    add("-map"); add("0:v:0")
                    add("-map"); add("1:a:0")
                    add("-c"); add("copy")
                    add("-avoid_negative_ts"); add("make_zero")
                    if (isMp4Output) {
                        add("-movflags"); add("+faststart")
                    }
                    add(outputPath)
                }.toTypedArray()
                val session = FFmpegKit.executeWithArguments(args)
                onComplete(ReturnCode.isSuccess(session.returnCode))
            } catch (_: Exception) {
                onComplete(false)
            }
        }
    }
}

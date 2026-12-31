package com.neo.neo_downloader_2

import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.ReturnCode
import java.util.concurrent.Executors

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
                    "-fflags", "+genpts",
                    "-avoid_negative_ts", "make_zero",
                    "-i", inputPath,
                    "-map", "0:v:0?",
                    "-map", "0:a:0?",
                    "-map", "0:s:0?",
                    "-dn",
                    "-c", "copy",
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
                    add("-i"); add(videoPath)
                    add("-i"); add(audioPath)
                    add("-map"); add("0:v:0")
                    add("-map"); add("1:a:0")
                    add("-c"); add("copy")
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

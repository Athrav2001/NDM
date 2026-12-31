package com.neo.downloader2

object NativeEngine {
    init {
        System.loadLibrary("neo_native")
    }

    external fun nativeInit(storageDir: String, httpClient: NativeHttpClient)
    external fun nativeOnHttpChunk(ctxPtr: Long, data: ByteArray, length: Int): Boolean
    external fun nativeAddDownload(
        url: String,
        folder: String,
        name: String,
        queueName: String,
        threads: Int
    ): Long

    external fun nativeStartDownload(id: Long): Boolean
    external fun nativePauseDownload(id: Long): Boolean
    external fun nativeCancelDownload(id: Long): Boolean
    external fun nativeRemoveDownload(id: Long, deleteFile: Boolean): Boolean
    external fun nativePauseAll()
    external fun nativeSetSpeedLimit(bytesPerSec: Long)
    external fun nativeGetSnapshotsJson(): String
    external fun nativeLoadAdBlockRules(rulesText: String): Int
    external fun nativeShouldBlockUrl(url: String): Boolean
    external fun nativeVerifyFileSha256(filePath: String, expectedHex: String): Boolean
}

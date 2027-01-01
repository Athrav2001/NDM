package com.neo.ndm

/** Thin JNI bridge over the C++20 libndm_engine.so runtime and AdBlock Ex. */
object NativeEngineBridge {
    init {
        System.loadLibrary("ndm_engine")
    }

    external fun engineVersion(): String
    external fun shouldKeepAliveService(activeDownloads: Int, mergingCount: Int, ytdlpExtracting: Int): Boolean

    external fun nativeManagerInit(storageDir: String): Int
    external fun nativeManagerRecover(): Int
    external fun nativeHasRecoverableRecords(storageDir: String): Boolean
    external fun nativeManagerShutdown()
    external fun nativeManagerPause(id: Long): Int
    external fun nativeManagerResume(id: Long): Int
    external fun nativeManagerCancel(id: Long): Int

    external fun nativeAdBlockLoadRules(rulesText: String): Int
    external fun nativeAdBlockShouldBlockEx(
        requestUrl: String,
        pageUrl: String,
        isMainFrame: Boolean,
    ): Boolean
}

package com.neo.neo_downloader_2

/** Small JNI surface over the ndm_* C API used by Android service code. */
class NativeEngineBridge {
    companion object {
        init {
            System.loadLibrary("ndm_engine")
        }
    }

    external fun engineVersion(): String
    external fun shouldKeepAliveService(activeDownloads: Int, mergingCount: Int, ytdlpExtracting: Int): Boolean
    external fun categoryAccepts(filename: String, url: String, fileTypesLines: String, urlPatternsLines: String): Boolean
    external fun perHostSettingsMatch(host: String, hostPatternsLines: String): Int
    external fun dispatchCompletionEvent(eventKind: Int, objectId: Long)
}

package com.neo.ndm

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
    external fun managerInit(storageDir: String): Int
    external fun managerRecover(): Int
    external fun managerPause(id: Long): Boolean
    external fun managerResume(id: Long): Boolean
    external fun managerCancel(id: Long): Boolean
    external fun managerHasRecoverableRecords(storageDir: String): Boolean
    external fun managerShutdown()
    external fun registerDownloadEventReceiver(receiver: DownloadForegroundService): Boolean
    external fun unregisterDownloadEventReceiver()
    external fun managerItemsJson(): String
}

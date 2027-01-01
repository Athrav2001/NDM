#include "ndm_engine.h"

#if defined(__ANDROID__)
#include <jni.h>
#include <mutex>
#include <string>

namespace {
JavaVM* g_java_vm = nullptr;
jobject g_download_event_receiver = nullptr;
jmethodID g_download_event_method = nullptr;
std::mutex g_download_event_mutex;

std::string from_java(JNIEnv* env, jstring value) {
    if (!value) return {};
    const char* chars = env->GetStringUTFChars(value, nullptr);
    if (!chars) return {};
    std::string result(chars);
    env->ReleaseStringUTFChars(value, chars);
    return result;
}

void on_manager_event(int32_t kind, int64_t id, int32_t status, int64_t downloaded,
    int64_t total, int32_t has_error, void*) {
    JavaVM* vm = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_download_event_mutex);
        vm = g_java_vm;
    }
    if (!vm) return;
    JNIEnv* env = nullptr;
    bool attached = false;
    const jint state = vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6);
    if (state == JNI_EDETACHED && vm->AttachCurrentThread(&env, nullptr) == JNI_OK) attached = true;
    else if (state != JNI_OK) return;
    jobject receiver = nullptr;
    jmethodID method = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_download_event_mutex);
        if (g_download_event_receiver && g_download_event_method) {
            receiver = env->NewLocalRef(g_download_event_receiver);
            method = g_download_event_method;
        }
    }
    if (!receiver || !method) { if (attached) vm->DetachCurrentThread(); return; }
    env->CallVoidMethod(receiver, method, static_cast<jint>(kind), static_cast<jlong>(id),
        static_cast<jint>(status), static_cast<jlong>(downloaded), static_cast<jlong>(total),
        has_error == 0 ? JNI_FALSE : JNI_TRUE);
    if (env->ExceptionCheck()) env->ExceptionClear();
    env->DeleteLocalRef(receiver);
    if (attached) vm->DetachCurrentThread();
}
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_neo_ndm_NativeEngineBridge_engineVersion(JNIEnv* env, jobject) {
    return env->NewStringUTF(ndm_engine_version());
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_shouldKeepAliveService(
    JNIEnv*, jobject, jint active_downloads, jint merging_count, jint ytdlp_extracting) {
    return ndm_should_keep_alive_service(active_downloads, merging_count, ytdlp_extracting) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_categoryAccepts(
    JNIEnv* env, jobject, jstring filename, jstring url, jstring file_types, jstring url_patterns) {
    const auto name = from_java(env, filename);
    const auto link = from_java(env, url);
    const auto types = from_java(env, file_types);
    const auto patterns = from_java(env, url_patterns);
    return ndm_category_accepts(name.c_str(), link.c_str(), types.c_str(), patterns.c_str()) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_perHostSettingsMatch(
    JNIEnv* env, jobject, jstring host, jstring patterns) {
    const auto host_text = from_java(env, host);
    const auto pattern_text = from_java(env, patterns);
    return ndm_per_host_settings_match(host_text.c_str(), pattern_text.c_str());
}
extern "C" JNIEXPORT void JNICALL
Java_com_neo_ndm_NativeEngineBridge_dispatchCompletionEvent(
    JNIEnv*, jobject, jint kind, jlong id) {
    ndm_dispatch_completion_event(kind, id);
}
extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerInit(JNIEnv* env, jobject, jstring storage_dir) {
    const auto path = from_java(env, storage_dir);
    return ndm_manager_init(path.c_str());
}
extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerRecover(JNIEnv*, jobject) {
    return ndm_manager_recover();
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerHasRecoverableRecords(JNIEnv* env, jobject, jstring storage_dir) {
    const auto path = from_java(env, storage_dir);
    return ndm_manager_has_recoverable_records(path.c_str()) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT void JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerShutdown(JNIEnv*, jobject) {
    ndm_manager_shutdown();
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_registerDownloadEventReceiver(JNIEnv* env, jobject, jobject receiver) {
    if (!receiver) return JNI_FALSE;
    JavaVM* vm = nullptr;
    if (env->GetJavaVM(&vm) != JNI_OK) return JNI_FALSE;
    jclass cls = env->GetObjectClass(receiver);
    if (!cls) return JNI_FALSE;
    const auto method = env->GetMethodID(cls, "onNativeDownloadEvent", "(IJIJJZ)V");
    if (!method) { env->DeleteLocalRef(cls); if (env->ExceptionCheck()) env->ExceptionClear(); return JNI_FALSE; }
    jobject global = env->NewGlobalRef(receiver);
    env->DeleteLocalRef(cls);
    if (!global) return JNI_FALSE;
    std::lock_guard<std::mutex> lock(g_download_event_mutex);
    if (g_download_event_receiver) env->DeleteGlobalRef(g_download_event_receiver);
    g_java_vm = vm;
    g_download_event_receiver = global;
    g_download_event_method = method;
    ndm_manager_set_event_callback(on_manager_event, nullptr);
    return JNI_TRUE;
}
extern "C" JNIEXPORT void JNICALL
Java_com_neo_ndm_NativeEngineBridge_unregisterDownloadEventReceiver(JNIEnv* env, jobject) {
    std::lock_guard<std::mutex> lock(g_download_event_mutex);
    ndm_manager_set_event_callback(nullptr, nullptr);
    if (g_download_event_receiver) env->DeleteGlobalRef(g_download_event_receiver);
    g_download_event_receiver = nullptr;
    g_download_event_method = nullptr;
}
extern "C" JNIEXPORT jstring JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerItemsJson(JNIEnv* env, jobject) {
    const auto required = ndm_manager_get_items_json(nullptr, 0);
    if (required <= 0 || required > 64 * 1024 * 1024) return env->NewStringUTF("[]");
    std::string json(static_cast<size_t>(required), '\0');
    if (ndm_manager_get_items_json(json.data(), json.size()) < 0) return env->NewStringUTF("[]");
    return env->NewStringUTF(json.c_str());
}
#endif

#include "ndm_engine.h"
#include "ndm_hls.hpp"

#if defined(__ANDROID__)
#include <jni.h>
#include <mutex>
#include <string>

namespace {
JavaVM* g_java_vm = nullptr;
jobject g_download_event_receiver = nullptr;
jmethodID g_download_event_method = nullptr;
jmethodID g_remux_method = nullptr;
jmethodID g_fallback_method = nullptr;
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

bool native_remux(const std::string& input, const std::string& output, int64_t timeout_minutes) {
    JavaVM* vm = nullptr;
    jobject receiver = nullptr;
    jmethodID method = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_download_event_mutex);
        vm = g_java_vm;
        method = g_remux_method;
    }
    if (!vm || !method) return false;
    JNIEnv* env = nullptr;
    bool attached = false;
    const jint state = vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6);
    if (state == JNI_EDETACHED && vm->AttachCurrentThread(&env, nullptr) == JNI_OK) attached = true;
    else if (state != JNI_OK) return false;
    {
        std::lock_guard<std::mutex> lock(g_download_event_mutex);
        if (g_download_event_receiver) receiver = env->NewLocalRef(g_download_event_receiver);
    }
    if (!receiver) { if (attached) vm->DetachCurrentThread(); return false; }
    jstring input_path = env->NewStringUTF(input.c_str());
    jstring output_path = env->NewStringUTF(output.c_str());
    const jboolean result = input_path && output_path
        ? env->CallBooleanMethod(receiver, method, input_path, output_path, static_cast<jlong>(timeout_minutes))
        : JNI_FALSE;
    const bool failed = env->ExceptionCheck();
    if (failed) env->ExceptionClear();
    if (input_path) env->DeleteLocalRef(input_path);
    if (output_path) env->DeleteLocalRef(output_path);
    env->DeleteLocalRef(receiver);
    if (attached) vm->DetachCurrentThread();
    return !failed && result == JNI_TRUE;
}

class JniYtDlpFallbackHandler final : public ndm::YtDlpFallbackHandler {
public:
    void download_to_file(const std::string& page_url, const std::optional<std::string>& format_id,
        const std::string& output_file, const std::optional<std::string>& user_agent,
        const std::string& process_id, const std::map<std::string, std::string>& headers,
        bool prefer_cookies, const std::optional<std::string>& info_json_path, Progress) override {
        JavaVM* vm = nullptr;
        jobject receiver = nullptr;
        jmethodID method = nullptr;
        {
            std::lock_guard<std::mutex> lock(g_download_event_mutex);
            vm = g_java_vm;
            method = g_fallback_method;
        }
        if (!vm || !method) throw std::runtime_error("yt-dlp fallback bridge is not registered");
        JNIEnv* env = nullptr;
        bool attached = false;
        const jint state = vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6);
        if (state == JNI_EDETACHED && vm->AttachCurrentThread(&env, nullptr) == JNI_OK) attached = true;
        else if (state != JNI_OK) throw std::runtime_error("cannot attach JNI fallback thread");
        {
            std::lock_guard<std::mutex> lock(g_download_event_mutex);
            if (g_download_event_receiver) receiver = env->NewLocalRef(g_download_event_receiver);
        }
        if (!receiver) { if (attached) vm->DetachCurrentThread(); throw std::runtime_error("download service is unavailable"); }
        std::string header_lines;
        for (const auto& [key, value] : headers) header_lines += key + ": " + value + "\n";
        const auto make = [env](const std::string& value) { return env->NewStringUTF(value.c_str()); };
        jstring page = make(page_url), output = make(output_file), agent = make(user_agent.value_or(""));
        jstring header_arg = make(header_lines), format = make(format_id.value_or(""));
        jstring info = make(info_json_path.value_or("")), process = make(process_id);
        const jboolean result = env->CallBooleanMethod(receiver, method, page, output, agent, header_arg,
            format, info, prefer_cookies ? JNI_TRUE : JNI_FALSE, process);
        const bool failed = env->ExceptionCheck();
        if (failed) env->ExceptionClear();
        env->DeleteLocalRef(page); env->DeleteLocalRef(output); env->DeleteLocalRef(agent);
        env->DeleteLocalRef(header_arg); env->DeleteLocalRef(format); env->DeleteLocalRef(info);
        env->DeleteLocalRef(process); env->DeleteLocalRef(receiver);
        if (attached) vm->DetachCurrentThread();
        if (failed || result != JNI_TRUE) throw std::runtime_error("yt-dlp fallback failed");
    }
    void cancel(const std::string&) override { }
};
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
Java_com_neo_ndm_NativeEngineBridge_managerPause(JNIEnv*, jobject, jlong id) {
    return ndm_manager_pause(static_cast<int64_t>(id)) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerResume(JNIEnv*, jobject, jlong id) {
    return ndm_manager_resume(static_cast<int64_t>(id)) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_managerCancel(JNIEnv*, jobject, jlong id) {
    return ndm_manager_cancel(static_cast<int64_t>(id)) == 1 ? JNI_TRUE : JNI_FALSE;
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
    const auto remux = env->GetMethodID(cls, "onNativeRemuxToMp4", "(Ljava/lang/String;Ljava/lang/String;J)Z");
    if (env->ExceptionCheck()) env->ExceptionClear();
    const auto fallback = env->GetMethodID(cls, "onNativeYtDlpFallback",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;ZLjava/lang/String;)Z");
    if (env->ExceptionCheck()) env->ExceptionClear();
    env->DeleteLocalRef(cls);
    if (!global) return JNI_FALSE;
    std::lock_guard<std::mutex> lock(g_download_event_mutex);
    if (g_download_event_receiver) env->DeleteGlobalRef(g_download_event_receiver);
    g_java_vm = vm;
    g_download_event_receiver = global;
    g_download_event_method = method;
    g_remux_method = remux;
    g_fallback_method = fallback;
    ndm::HlsRemuxBridge::set_handlers(native_remux, {});
    ndm::YtDlpFallbackBridge::set_handler(std::make_shared<JniYtDlpFallbackHandler>());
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
    g_remux_method = nullptr;
    g_fallback_method = nullptr;
    ndm::HlsRemuxBridge::set_handlers({}, {});
    ndm::YtDlpFallbackBridge::set_handler({});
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

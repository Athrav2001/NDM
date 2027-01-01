#include "ndm_engine.h"

#include <fstream>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>
#include <sys/stat.h>

#if defined(__ANDROID__)
#include <jni.h>
#endif

namespace {

#if defined(__ANDROID__)
JavaVM* g_java_vm = nullptr;
std::mutex g_cancel_mutex;
std::unordered_map<int64_t, std::vector<std::shared_ptr<std::atomic_bool>>> g_http_cancellations;
std::mutex g_progress_mutex;
ndm_http_progress_callback g_progress_callback = nullptr;
void* g_progress_user_data = nullptr;

void report_progress(int64_t id, int64_t received, int64_t length) {
    ndm_http_progress_callback callback = nullptr;
    void* user_data = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_progress_mutex);
        callback = g_progress_callback;
        user_data = g_progress_user_data;
    }
    if (callback) callback(id, received, length, user_data);
}

bool has_exception(JNIEnv* env) {
    if (!env->ExceptionCheck()) return false;
    env->ExceptionClear();
    return true;
}

struct EnvScope {
    JNIEnv* env = nullptr;
    bool attached = false;

    EnvScope() {
        if (!g_java_vm) return;
        void* raw_env = nullptr;
        const jint state = g_java_vm->GetEnv(&raw_env, JNI_VERSION_1_6);
        if (state == JNI_OK) {
            env = static_cast<JNIEnv*>(raw_env);
        } else if (state == JNI_EDETACHED &&
                   g_java_vm->AttachCurrentThread(&env, nullptr) == JNI_OK) {
            attached = true;
        }
    }

    ~EnvScope() {
        if (attached && g_java_vm) g_java_vm->DetachCurrentThread();
    }
};

jstring to_java_string(JNIEnv* env, const std::string& value) {
    return env->NewStringUTF(value.c_str());
}

#endif

} // namespace

#if defined(__ANDROID__)
extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void*) {
    g_java_vm = vm;
    return JNI_VERSION_1_6;
}
#endif

extern "C" {

NDM_API int32_t ndm_http_get_to_file(
    int64_t download_id,
    const char* url,
    const char* headers_lines,
    const char* dest_path,
    int64_t range_start,
    int64_t range_end,
    int64_t speed_limit_bps,
    int32_t append,
    int32_t* http_status,
    int64_t* bytes_written
) {
    if (http_status) *http_status = 0;
    if (bytes_written) *bytes_written = 0;
    if (download_id < 0 || !url || url[0] == '\0' || !dest_path || dest_path[0] == '\0') return -1;

#if !defined(__ANDROID__)
    (void)headers_lines;
    (void)range_start;
    (void)range_end;
    (void)speed_limit_bps;
    (void)append;
    return -100;
#else
    auto cancelled = std::make_shared<std::atomic_bool>(false);
    {
        std::lock_guard<std::mutex> lock(g_cancel_mutex);
        g_http_cancellations[download_id].push_back(cancelled);
    }
    const auto clear_task = [&]() {
        std::lock_guard<std::mutex> lock(g_cancel_mutex);
        const auto it = g_http_cancellations.find(download_id);
        if (it != g_http_cancellations.end()) {
            auto& tokens = it->second;
            tokens.erase(std::remove(tokens.begin(), tokens.end(), cancelled), tokens.end());
            if (tokens.empty()) g_http_cancellations.erase(it);
        }
    };
    EnvScope scope;
    JNIEnv* env = scope.env;
    if (!env) {
        clear_task();
        return -2;
    }

    jclass url_class = env->FindClass("java/net/URL");
    if (!url_class || has_exception(env)) {
        clear_task();
        return -3;
    }
    jmethodID url_ctor = env->GetMethodID(url_class, "<init>", "(Ljava/lang/String;)V");
    jmethodID open_connection = env->GetMethodID(
        url_class, "openConnection", "()Ljava/net/URLConnection;");
    if (!url_ctor || !open_connection || has_exception(env)) {
        env->DeleteLocalRef(url_class);
        clear_task();
        return -4;
    }

    jstring jurl = to_java_string(env, url);
    jobject url_object = env->NewObject(url_class, url_ctor, jurl);
    jobject connection = url_object ? env->CallObjectMethod(url_object, open_connection) : nullptr;
    if (!connection || has_exception(env)) {
        env->DeleteLocalRef(jurl);
        if (url_object) env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(url_class);
        clear_task();
        return -5;
    }

    jclass http_class = env->FindClass("java/net/HttpURLConnection");
    if (!http_class || !env->IsInstanceOf(connection, http_class) || has_exception(env)) {
        if (http_class) env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return -6;
    }

    const jmethodID set_follow = env->GetMethodID(http_class, "setInstanceFollowRedirects", "(Z)V");
    const jmethodID set_connect_timeout = env->GetMethodID(http_class, "setConnectTimeout", "(I)V");
    const jmethodID set_read_timeout = env->GetMethodID(http_class, "setReadTimeout", "(I)V");
    const jmethodID set_method = env->GetMethodID(http_class, "setRequestMethod", "(Ljava/lang/String;)V");
    const jmethodID set_header = env->GetMethodID(
        http_class, "setRequestProperty", "(Ljava/lang/String;Ljava/lang/String;)V");
    const jmethodID get_response = env->GetMethodID(http_class, "getResponseCode", "()I");
    const jmethodID get_content_length = env->GetMethodID(http_class, "getContentLengthLong", "()J");
    const jmethodID get_input = env->GetMethodID(http_class, "getInputStream", "()Ljava/io/InputStream;");
    const jmethodID get_error = env->GetMethodID(http_class, "getErrorStream", "()Ljava/io/InputStream;");
    const jmethodID disconnect = env->GetMethodID(http_class, "disconnect", "()V");
    if (!set_follow || !set_connect_timeout || !set_read_timeout || !set_method || !set_header ||
        !get_response || !get_input || !get_error || !disconnect || !get_content_length || has_exception(env)) {
        env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return -7;
    }

    env->CallVoidMethod(connection, set_follow, JNI_TRUE);
    env->CallVoidMethod(connection, set_connect_timeout, 20000);
    env->CallVoidMethod(connection, set_read_timeout, 60000);

    std::istringstream headers(headers_lines ? headers_lines : "");
    std::string line;
    bool head_request = false;
    while (std::getline(headers, line)) {
        const auto colon = line.find(':');
        if (colon == std::string::npos || colon == 0) continue;
        const std::string key = line.substr(0, colon);
        const std::string value = line.substr(colon + 1);
        if (key == "X-NDM-Request-Method" && value == " HEAD") { head_request = true; continue; }
        jstring jkey = to_java_string(env, key);
        jstring jvalue = to_java_string(env, value);
        env->CallVoidMethod(connection, set_header, jkey, jvalue);
        env->DeleteLocalRef(jvalue);
        env->DeleteLocalRef(jkey);
        if (has_exception(env)) break;
    }

    if (head_request && !env->ExceptionCheck()) {
        jstring method = to_java_string(env, "HEAD");
        env->CallVoidMethod(connection, set_method, method);
        env->DeleteLocalRef(method);
    }

    if (range_start >= 0 && !env->ExceptionCheck()) {
        std::string range = "bytes=" + std::to_string(range_start) + "-";
        if (range_end >= range_start) range += std::to_string(range_end);
        jstring jkey = to_java_string(env, "Range");
        jstring jvalue = to_java_string(env, range);
        env->CallVoidMethod(connection, set_header, jkey, jvalue);
        env->DeleteLocalRef(jvalue);
        env->DeleteLocalRef(jkey);
    }
    if (has_exception(env)) {
        env->CallVoidMethod(connection, disconnect);
        env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return -8;
    }

    const jint status = env->CallIntMethod(connection, get_response);
    if (has_exception(env)) {
        env->CallVoidMethod(connection, disconnect);
        env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return -9;
    }
    if (http_status) *http_status = status;
    const int64_t expected_length = env->CallLongMethod(connection, get_content_length);
    if (has_exception(env)) {
        env->CallVoidMethod(connection, disconnect);
        env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return -9;
    }

    if (head_request) {
        if (bytes_written) *bytes_written = expected_length;
        env->CallVoidMethod(connection, disconnect);
        env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return 0;
    }

    jobject input = status >= 400
        ? env->CallObjectMethod(connection, get_error)
        : env->CallObjectMethod(connection, get_input);
    if (status >= 400 || !input || has_exception(env)) {
        if (input) env->DeleteLocalRef(input);
        env->CallVoidMethod(connection, disconnect);
        env->DeleteLocalRef(http_class);
        env->DeleteLocalRef(connection);
        env->DeleteLocalRef(url_object);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_class);
        clear_task();
        return status >= 400 ? status : -10;
    }

    jclass input_class = env->FindClass("java/io/InputStream");
    const jmethodID read = input_class
        ? env->GetMethodID(input_class, "read", "([BII)I") : nullptr;
    const jmethodID close = input_class
        ? env->GetMethodID(input_class, "close", "()V") : nullptr;
    jbyteArray buffer = env->NewByteArray(64 * 1024);
    const bool should_append = append != 0 && status == 206;
    std::ofstream output(dest_path, std::ios::binary |
        (should_append ? std::ios::app : std::ios::trunc));
    int64_t total = 0;
    bool ok = input_class && read && close && buffer && output.is_open() && !has_exception(env);
    while (ok) {
        if (cancelled->load()) {
            ok = false;
            break;
        }
        const jint count = env->CallIntMethod(input, read, buffer, 0, 64 * 1024);
        if (has_exception(env)) {
            ok = false;
            break;
        }
        if (count < 0) break;
        if (count == 0) continue;
        std::string chunk(static_cast<size_t>(count), '\0');
        env->GetByteArrayRegion(buffer, 0, count, reinterpret_cast<jbyte*>(chunk.data()));
        if (has_exception(env)) {
            ok = false;
            break;
        }
        output.write(chunk.data(), count);
        if (!output.good()) {
            ok = false;
            break;
        }
        total += count;
        report_progress(download_id, total, expected_length);
        if (speed_limit_bps > 0) {
            const int32_t delay = ndm_speed_limit_delay_ms(download_id, count, speed_limit_bps);
            if (delay > 0) std::this_thread::sleep_for(std::chrono::milliseconds(delay));
        }
    }

    if (input_class && close) env->CallVoidMethod(input, close);
    output.flush();
    ok = ok && output.good();
    output.close();
    env->CallVoidMethod(connection, disconnect);
    if (bytes_written) *bytes_written = total;

    if (buffer) env->DeleteLocalRef(buffer);
    if (input_class) env->DeleteLocalRef(input_class);
    env->DeleteLocalRef(input);
    env->DeleteLocalRef(http_class);
    env->DeleteLocalRef(connection);
    env->DeleteLocalRef(url_object);
    env->DeleteLocalRef(jurl);
    env->DeleteLocalRef(url_class);
    clear_task();
    return cancelled->load() ? -12 : (ok ? 0 : -11);
#endif
}

NDM_API void ndm_http_cancel(int64_t download_id) {
#if defined(__ANDROID__)
    std::lock_guard<std::mutex> lock(g_cancel_mutex);
    const auto it = g_http_cancellations.find(download_id);
    if (it != g_http_cancellations.end()) {
        for (const auto& token : it->second) token->store(true);
    }
#else
    (void)download_id;
#endif
}

NDM_API void ndm_http_set_progress_callback(ndm_http_progress_callback callback, void* user_data) {
#if defined(__ANDROID__)
    std::lock_guard<std::mutex> lock(g_progress_mutex);
    g_progress_callback = callback;
    g_progress_user_data = user_data;
#else
    (void)callback;
    (void)user_data;
#endif
}

NDM_API int64_t ndm_file_size_bytes(const char* file_path) {
    if (!file_path || file_path[0] == '\0') return -1;
    struct stat st {};
    if (::stat(file_path, &st) != 0 || !S_ISREG(st.st_mode)) return -1;
    return static_cast<int64_t>(st.st_size);
}

} // extern "C"

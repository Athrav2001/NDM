#include <jni.h>
#include <android/log.h>

#include "neo/adblock_engine.hpp"
#include "neo/engine.hpp"
#include "neo/filename_util.hpp"
#include "neo/http_client.hpp"
#include "neo/json.hpp"
#include "neo/sha256.hpp"
#include "neo/update_checker.hpp"

#include <memory>
#include <mutex>
#include <string>

#define LOG_TAG "NeoNative"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

JavaVM* g_vm = nullptr;
std::mutex g_engine_mutex;
std::unique_ptr<neo::NeoEngine> g_engine;

std::string jstring_to_std(JNIEnv* env, jstring js) {
    if (!js) return {};
    const char* chars = env->GetStringUTFChars(js, nullptr);
    if (!chars) return {};
    std::string out(chars);
    env->ReleaseStringUTFChars(js, chars);
    return out;
}

class JniThreadScope {
public:
    JniThreadScope() {
        if (!g_vm) return;
        jint st = g_vm->GetEnv(reinterpret_cast<void**>(&env_), JNI_VERSION_1_6);
        if (st == JNI_EDETACHED) {
            if (g_vm->AttachCurrentThread(&env_, nullptr) == JNI_OK) {
                attached_ = true;
            }
        }
    }
    ~JniThreadScope() {
        if (attached_ && g_vm) {
            g_vm->DetachCurrentThread();
        }
    }
    JNIEnv* env() const { return env_; }

private:
    JNIEnv* env_ = nullptr;
    bool attached_ = false;
};

// Bridges C++ HttpClient calls to Kotlin NativeHttpClient (HttpURLConnection).
class AndroidJniHttpClient : public neo::HttpClient {
public:
    AndroidJniHttpClient(JNIEnv* env, jobject http_obj) {
        http_global_ref_ = env->NewGlobalRef(http_obj);
        jclass cls = env->GetObjectClass(http_global_ref_);
        head_method_ = env->GetMethodID(cls, "headJson", "(Ljava/lang/String;Ljava/lang/String;II)Ljava/lang/String;");
        stream_method_ = env->GetMethodID(cls, "streamToNative", "(Ljava/lang/String;Ljava/lang/String;IIJ)Ljava/lang/String;");
    }

    ~AndroidJniHttpClient() override {
        if (!http_global_ref_) return;
        JniThreadScope scope;
        if (scope.env()) {
            scope.env()->DeleteGlobalRef(http_global_ref_);
        }
    }

    static std::string headers_to_json(const std::map<std::string, std::string>& hdrs) {
        neo::JsonValue::Object obj;
        for (const auto& [k, v] : hdrs) obj[k] = v;
        return neo::JsonValue(std::move(obj)).dump(false);
    }

    static neo::HttpResponseMeta parse_meta_json(const std::string& json_str) {
        neo::HttpResponseMeta meta;
        auto parsed = neo::JsonValue::parse(json_str);
        if (!parsed || !parsed->is_object()) {
            meta.error = "Invalid HTTP bridge response";
            return meta;
        }
        meta.status_code = static_cast<int>(parsed->get_int("status_code", 0));
        meta.effective_url = parsed->get_string("effective_url");
        meta.content_length = parsed->get_int("content_length", -1);
        meta.supports_ranges = parsed->get_bool("supports_ranges", false);
        meta.content_type = parsed->get_string("content_type");
        meta.content_disposition = parsed->get_string("content_disposition");
        meta.etag = parsed->get_string("etag");
        meta.last_modified = parsed->get_string("last_modified");
        meta.error = parsed->get_string("error");
        return meta;
    }

    neo::HttpResponseMeta head(const neo::HttpRequest& req,
                               const std::atomic<bool>*) override {
        JniThreadScope scope;
        JNIEnv* env = scope.env();
        if (!env || !http_global_ref_ || !head_method_) {
            neo::HttpResponseMeta m;
            m.error = "JNI unavailable";
            return m;
        }
        jstring jurl = env->NewStringUTF(req.url.c_str());
        jstring jhdr = env->NewStringUTF(headers_to_json(req.headers).c_str());
        auto jres = static_cast<jstring>(env->CallObjectMethod(
            http_global_ref_, head_method_, jurl, jhdr,
            static_cast<jint>(req.connect_timeout_ms), static_cast<jint>(req.read_timeout_ms)));
        std::string res = jstring_to_std(env, jres);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(jhdr);
        if (jres) env->DeleteLocalRef(jres);
        return parse_meta_json(res);
    }

    struct StreamContext {
        const neo::HttpDataCallback* on_data;
        const std::atomic<bool>* cancel_flag;
    };

    neo::HttpResponseMeta stream(const neo::HttpRequest& req,
                                 const neo::HttpHeaderCallback& on_headers,
                                 const neo::HttpDataCallback& on_data,
                                 const std::atomic<bool>* cancel_flag) override {
        JniThreadScope scope;
        JNIEnv* env = scope.env();
        if (!env || !http_global_ref_ || !stream_method_) {
            neo::HttpResponseMeta m;
            m.error = "JNI unavailable";
            return m;
        }
        StreamContext ctx{&on_data, cancel_flag};
        jstring jurl = env->NewStringUTF(req.url.c_str());
        jstring jhdr = env->NewStringUTF(headers_to_json(req.headers).c_str());
        auto jres = static_cast<jstring>(env->CallObjectMethod(
            http_global_ref_, stream_method_, jurl, jhdr,
            static_cast<jint>(req.connect_timeout_ms), static_cast<jint>(req.read_timeout_ms),
            reinterpret_cast<jlong>(&ctx)));
        std::string res = jstring_to_std(env, jres);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(jhdr);
        if (jres) env->DeleteLocalRef(jres);

        neo::HttpResponseMeta meta = parse_meta_json(res);
        if (on_headers) on_headers(meta);
        return meta;
    }

private:
    jobject http_global_ref_ = nullptr;
    jmethodID head_method_ = nullptr;
    jmethodID stream_method_ = nullptr;
};

} // namespace

extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void*) {
    g_vm = vm;
    LOGI("Neo Downloader 2 C++20 native engine loaded");
    return JNI_VERSION_1_6;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativeOnHttpChunk(
    JNIEnv* env, jobject, jlong ctx_ptr, jbyteArray data, jint length) {
    if (ctx_ptr == 0 || length <= 0) return JNI_TRUE;
    auto* ctx = reinterpret_cast<AndroidJniHttpClient::StreamContext*>(ctx_ptr);
    if (ctx->cancel_flag && ctx->cancel_flag->load(std::memory_order_relaxed)) {
        return JNI_FALSE;
    }
    if (!ctx->on_data || !(*ctx->on_data)) return JNI_TRUE;
    jbyte* bytes = env->GetByteArrayElements(data, nullptr);
    if (!bytes) return JNI_FALSE;
    bool keep_going = (*ctx->on_data)(reinterpret_cast<const uint8_t*>(bytes), static_cast<size_t>(length));
    env->ReleaseByteArrayElements(data, bytes, JNI_ABORT);
    return keep_going ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_com_neo_downloader2_NativeEngine_nativeInit(
    JNIEnv* env, jobject, jstring storage_dir, jobject http_client_obj) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    if (g_engine) return;
    std::string dir = jstring_to_std(env, storage_dir);
    auto http = std::make_shared<AndroidJniHttpClient>(env, http_client_obj);
    neo::DownloadConfig cfg;
    cfg.default_thread_count = 4;
    cfg.max_concurrent_downloads = 3;
    cfg.auto_remux_hls_to_mp4 = true;
    g_engine = std::make_unique<neo::NeoEngine>(dir, http, cfg);
    LOGI("NeoEngine initialized at %s", dir.c_str());
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_neo_downloader2_NativeEngine_nativeAddDownload(
    JNIEnv* env, jobject, jstring url, jstring folder, jstring name, jstring queue_name, jint threads) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    if (!g_engine) return -1;
    return static_cast<jlong>(g_engine->add_download(
        jstring_to_std(env, url),
        jstring_to_std(env, folder),
        jstring_to_std(env, name),
        jstring_to_std(env, queue_name),
        static_cast<int>(threads)));
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativeStartDownload(JNIEnv*, jobject, jlong id) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    return (g_engine && g_engine->start_download(static_cast<int64_t>(id))) ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativePauseDownload(JNIEnv*, jobject, jlong id) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    return (g_engine && g_engine->pause_download(static_cast<int64_t>(id))) ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativeCancelDownload(JNIEnv*, jobject, jlong id) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    return (g_engine && g_engine->cancel_download(static_cast<int64_t>(id))) ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativeRemoveDownload(
    JNIEnv*, jobject, jlong id, jboolean delete_file) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    return (g_engine && g_engine->remove_download(static_cast<int64_t>(id), delete_file == JNI_TRUE))
               ? JNI_TRUE
               : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_com_neo_downloader2_NativeEngine_nativePauseAll(JNIEnv*, jobject) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    if (g_engine) g_engine->pause_all();
}

extern "C" JNIEXPORT void JNICALL
Java_com_neo_downloader2_NativeEngine_nativeSetSpeedLimit(JNIEnv*, jobject, jlong bps) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    if (g_engine) g_engine->set_global_speed_limit(static_cast<int64_t>(bps));
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_neo_downloader2_NativeEngine_nativeGetSnapshotsJson(JNIEnv* env, jobject) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    std::string json = g_engine ? g_engine->snapshots_as_json() : "[]";
    return env->NewStringUTF(json.c_str());
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_downloader2_NativeEngine_nativeLoadAdBlockRules(JNIEnv* env, jobject, jstring rules_text) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    if (!g_engine) return 0;
    return static_cast<jint>(g_engine->adblock().load_rules_text(jstring_to_std(env, rules_text)));
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativeShouldBlockUrl(JNIEnv* env, jobject, jstring url) {
    std::lock_guard<std::mutex> lock(g_engine_mutex);
    if (!g_engine) return JNI_FALSE;
    return g_engine->adblock().should_block(jstring_to_std(env, url)) ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_downloader2_NativeEngine_nativeVerifyFileSha256(
    JNIEnv* env, jobject, jstring file_path, jstring expected_hex) {
    return neo::Sha256::verify_file(jstring_to_std(env, file_path), jstring_to_std(env, expected_hex))
               ? JNI_TRUE
               : JNI_FALSE;
}

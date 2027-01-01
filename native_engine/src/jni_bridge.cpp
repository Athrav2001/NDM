#include "ndm_core.hpp"
#include "ndm_engine.h"

#include <atomic>
#include <cstdint>
#include <string>
#include <vector>

#if defined(__ANDROID__)
#include <android/log.h>
#include <jni.h>
#define NDM_LOGI(...) __android_log_print(ANDROID_LOG_INFO, "NDM-Native", __VA_ARGS__)
#define NDM_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "NDM-Native", __VA_ARGS__)
#endif

namespace ndm::core {

#if defined(__ANDROID__)
namespace {

JavaVM* g_vm = nullptr;

bool clear_jni_exception(JNIEnv* env) {
    if (!env->ExceptionCheck()) return false;
    env->ExceptionClear();
    return true;
}

std::string take_jni_exception_message(JNIEnv* env) {
    if (!env->ExceptionCheck()) return "";
    jthrowable ex = env->ExceptionOccurred();
    env->ExceptionClear();
    if (!ex) return "unknown Java exception";
    std::string out;
    jclass thr_cls = env->FindClass("java/lang/Throwable");
    if (thr_cls) {
        const jmethodID to_str = env->GetMethodID(thr_cls, "toString", "()Ljava/lang/String;");
        if (to_str) {
            jstring jmsg = static_cast<jstring>(env->CallObjectMethod(ex, to_str));
            if (jmsg && !env->ExceptionCheck()) {
                const char* chars = env->GetStringUTFChars(jmsg, nullptr);
                if (chars) {
                    out = chars;
                    env->ReleaseStringUTFChars(jmsg, chars);
                }
                env->DeleteLocalRef(jmsg);
            } else {
                env->ExceptionClear();
            }
        }
        env->DeleteLocalRef(thr_cls);
    }
    env->DeleteLocalRef(ex);
    return out.empty() ? "unknown Java exception" : out;
}

struct EnvScope {
    JNIEnv* env = nullptr;
    bool attached = false;

    EnvScope() {
        if (!g_vm) return;
        void* raw = nullptr;
        const jint st = g_vm->GetEnv(&raw, JNI_VERSION_1_6);
        if (st == JNI_OK) {
            env = static_cast<JNIEnv*>(raw);
        } else if (st == JNI_EDETACHED && g_vm->AttachCurrentThread(&env, nullptr) == JNI_OK) {
            attached = true;
        }
    }

    ~EnvScope() {
        if (attached && g_vm) g_vm->DetachCurrentThread();
    }
};

std::string from_jstring(JNIEnv* env, jstring js) {
    if (!js) return "";
    const char* chars = env->GetStringUTFChars(js, nullptr);
    if (!chars) return "";
    std::string out(chars);
    env->ReleaseStringUTFChars(js, chars);
    return out;
}

void capture_response_headers(JNIEnv* env, jobject conn, jclass http_class, HttpResponse& resp) {
    const jmethodID get_key = env->GetMethodID(http_class, "getHeaderFieldKey", "(I)Ljava/lang/String;");
    const jmethodID get_val = env->GetMethodID(http_class, "getHeaderField", "(I)Ljava/lang/String;");
    if (!get_key || !get_val || clear_jni_exception(env)) return;

    // Day-1 fix [b]: capture ALL response headers (Accept-Ranges, Content-Range, ETag,
    // Last-Modified, Content-Disposition, Content-Type, Location, etc.)
    for (jint i = 0; i < 128; ++i) {
        jstring jval = static_cast<jstring>(env->CallObjectMethod(conn, get_val, i));
        if (clear_jni_exception(env)) break;
        jstring jkey = static_cast<jstring>(env->CallObjectMethod(conn, get_key, i));
        if (clear_jni_exception(env)) {
            if (jval) env->DeleteLocalRef(jval);
            break;
        }
        if (!jkey && !jval) break;
        if (jkey && jval) {
            const std::string k = trim(from_jstring(env, jkey));
            const std::string v = trim(from_jstring(env, jval));
            if (!k.empty() && !v.empty()) {
                resp.headers[k] = v;
            }
        }
        if (jkey) env->DeleteLocalRef(jkey);
        if (jval) env->DeleteLocalRef(jval);
    }
}

} // namespace

HttpResponse android_jni_http_execute(
    const HttpRequest& req,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const HttpChunkCallback& on_chunk
) {
    HttpResponse resp;
    resp.final_url = req.url;

    EnvScope scope;
    JNIEnv* env = scope.env;
    if (!env) {
        NDM_LOGE("HTTP %s %s failed: JNIEnv unavailable (g_vm=%p)", req.method.c_str(), req.url.c_str(), static_cast<void*>(g_vm));
        resp.error_code = -2;
        resp.error_message = "JNIEnv unavailable";
        return resp;
    }

    NDM_LOGI("HTTP %s %s range=%lld-%lld", req.method.c_str(), req.url.c_str(),
             static_cast<long long>(req.range_start), static_cast<long long>(req.range_end));

    jclass url_cls = env->FindClass("java/net/URL");
    if (!url_cls || clear_jni_exception(env)) {
        resp.error_code = -3;
        resp.error_message = "java.net.URL not found";
        return resp;
    }
    const jmethodID url_ctor = env->GetMethodID(url_cls, "<init>", "(Ljava/lang/String;)V");
    const jmethodID open_conn = env->GetMethodID(url_cls, "openConnection", "()Ljava/net/URLConnection;");
    jstring jurl = env->NewStringUTF(req.url.c_str());
    jobject url_obj = (url_ctor && jurl) ? env->NewObject(url_cls, url_ctor, jurl) : nullptr;
    jobject conn = (url_obj && open_conn) ? env->CallObjectMethod(url_obj, open_conn) : nullptr;
    if (!conn || clear_jni_exception(env)) {
        if (jurl) env->DeleteLocalRef(jurl);
        if (url_obj) env->DeleteLocalRef(url_obj);
        env->DeleteLocalRef(url_cls);
        resp.error_code = -4;
        resp.error_message = "failed to open URL connection";
        return resp;
    }

    jclass http_cls = env->FindClass("java/net/HttpURLConnection");
    if (!http_cls || !env->IsInstanceOf(conn, http_cls) || clear_jni_exception(env)) {
        if (http_cls) env->DeleteLocalRef(http_cls);
        env->DeleteLocalRef(conn);
        env->DeleteLocalRef(url_obj);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_cls);
        resp.error_code = -5;
        resp.error_message = "not an HttpURLConnection";
        return resp;
    }

    const jmethodID set_follow = env->GetMethodID(http_cls, "setInstanceFollowRedirects", "(Z)V");
    const jmethodID set_ct = env->GetMethodID(http_cls, "setConnectTimeout", "(I)V");
    const jmethodID set_rt = env->GetMethodID(http_cls, "setReadTimeout", "(I)V");
    const jmethodID set_method = env->GetMethodID(http_cls, "setRequestMethod", "(Ljava/lang/String;)V");
    const jmethodID set_prop = env->GetMethodID(http_cls, "setRequestProperty", "(Ljava/lang/String;Ljava/lang/String;)V");
    const jmethodID get_code = env->GetMethodID(http_cls, "getResponseCode", "()I");
    const jmethodID get_len = env->GetMethodID(http_cls, "getContentLengthLong", "()J");
    const jmethodID get_in = env->GetMethodID(http_cls, "getInputStream", "()Ljava/io/InputStream;");
    const jmethodID get_err = env->GetMethodID(http_cls, "getErrorStream", "()Ljava/io/InputStream;");
    const jmethodID disconnect = env->GetMethodID(http_cls, "disconnect", "()V");

    // Day-1 fix [c]: disable internal follow so C++20 handles cross-protocol redirects (http <-> https)
    env->CallVoidMethod(conn, set_follow, JNI_FALSE);
    env->CallVoidMethod(conn, set_ct, req.connect_timeout_ms);
    env->CallVoidMethod(conn, set_rt, req.read_timeout_ms);

    if (set_method && !req.method.empty()) {
        jstring jm = env->NewStringUTF(req.method.c_str());
        env->CallVoidMethod(conn, set_method, jm);
        env->DeleteLocalRef(jm);
    }

    // Day-1 fix [a]: strictly trimmed request headers
    if (set_prop) {
        for (const auto& [k, v] : req.headers) {
            const std::string tk = trim(k);
            const std::string tv = trim(v);
            if (tk.empty() || tv.empty()) continue;
            jstring jk = env->NewStringUTF(tk.c_str());
            jstring jv = env->NewStringUTF(tv.c_str());
            env->CallVoidMethod(conn, set_prop, jk, jv);
            env->DeleteLocalRef(jv);
            env->DeleteLocalRef(jk);
        }
        if (req.range_start >= 0) {
            std::string rv = "bytes=" + std::to_string(req.range_start) + "-";
            if (req.range_end >= req.range_start) rv += std::to_string(req.range_end);
            jstring jk = env->NewStringUTF("Range");
            jstring jv = env->NewStringUTF(rv.c_str());
            env->CallVoidMethod(conn, set_prop, jk, jv);
            env->DeleteLocalRef(jv);
            env->DeleteLocalRef(jk);
        }
    }

    if (clear_jni_exception(env)) {
        env->CallVoidMethod(conn, disconnect);
        env->DeleteLocalRef(http_cls);
        env->DeleteLocalRef(conn);
        env->DeleteLocalRef(url_obj);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_cls);
        resp.error_code = -6;
        resp.error_message = "failed to configure HTTP request";
        return resp;
    }

    const jint status = env->CallIntMethod(conn, get_code);
    if (env->ExceptionCheck()) {
        const std::string ex_msg = take_jni_exception_message(env);
        NDM_LOGE("HTTP %s %s getResponseCode exception: %s", req.method.c_str(), req.url.c_str(), ex_msg.c_str());
        env->CallVoidMethod(conn, disconnect);
        clear_jni_exception(env);
        env->DeleteLocalRef(http_cls);
        env->DeleteLocalRef(conn);
        env->DeleteLocalRef(url_obj);
        env->DeleteLocalRef(jurl);
        env->DeleteLocalRef(url_cls);
        resp.error_code = -7;
        resp.error_message = ex_msg.empty() ? "network request failed" : ex_msg;
        return resp;
    }
    resp.status_code = status;
    resp.content_length = env->CallLongMethod(conn, get_len);
    clear_jni_exception(env);
    NDM_LOGI("HTTP %s %s -> status=%d len=%lld", req.method.c_str(), req.url.c_str(),
             static_cast<int>(status), static_cast<long long>(resp.content_length));

    // Day-1 fix [b]: capture ALL response headers
    capture_response_headers(env, conn, http_cls, resp);

    // Day-1 fix [d]: live streaming chunk callback (only for non-HEAD, non-redirect, non-error)
    if (req.method != "HEAD" && status >= 200 && status < 300 && on_chunk) {
        jobject input = env->CallObjectMethod(conn, get_in);
        if (input && !clear_jni_exception(env)) {
            jclass in_cls = env->FindClass("java/io/InputStream");
            const jmethodID read_id = in_cls ? env->GetMethodID(in_cls, "read", "([BII)I") : nullptr;
            const jmethodID close_id = in_cls ? env->GetMethodID(in_cls, "close", "()V") : nullptr;
            constexpr jint kBufSize = 64 * 1024;
            jbyteArray jbuf = env->NewByteArray(kBufSize);
            std::vector<uint8_t> native_buf(kBufSize);

            if (in_cls && read_id && close_id && jbuf) {
                while (true) {
                    if (cancel_token && cancel_token->load()) {
                        resp.error_code = -999;
                        resp.error_message = "cancelled";
                        break;
                    }
                    const jint n = env->CallIntMethod(input, read_id, jbuf, 0, kBufSize);
                    if (clear_jni_exception(env)) {
                        resp.error_code = -8;
                        resp.error_message = "stream read error";
                        break;
                    }
                    if (n < 0) break;
                    if (n == 0) continue;
                    env->GetByteArrayRegion(jbuf, 0, n, reinterpret_cast<jbyte*>(native_buf.data()));
                    if (!on_chunk(native_buf.data(), static_cast<size_t>(n))) {
                        resp.error_code = (cancel_token && cancel_token->load()) ? -999 : -9;
                        resp.error_message = "chunk callback aborted";
                        break;
                    }
                }
                env->CallVoidMethod(input, close_id);
                clear_jni_exception(env);
            }
            if (jbuf) env->DeleteLocalRef(jbuf);
            if (in_cls) env->DeleteLocalRef(in_cls);
            env->DeleteLocalRef(input);
        } else {
            if (input) env->DeleteLocalRef(input);
            resp.error_code = -10;
            resp.error_message = "cannot open input stream";
        }
    } else if (status >= 400 && get_err) {
        jobject err_in = env->CallObjectMethod(conn, get_err);
        if (err_in) env->DeleteLocalRef(err_in);
        clear_jni_exception(env);
    }

    env->CallVoidMethod(conn, disconnect);
    clear_jni_exception(env);
    env->DeleteLocalRef(http_cls);
    env->DeleteLocalRef(conn);
    env->DeleteLocalRef(url_obj);
    env->DeleteLocalRef(jurl);
    env->DeleteLocalRef(url_cls);
    return resp;
}

#else

HttpResponse android_jni_http_execute(
    const HttpRequest& req,
    const std::shared_ptr<std::atomic_bool>&,
    const HttpChunkCallback&
) {
    HttpResponse resp;
    resp.final_url = req.url;
    resp.error_code = -100;
    resp.error_message = "JNI transport unavailable on non-Android host";
    return resp;
}

#endif

} // namespace ndm::core

#if defined(__ANDROID__)
extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void*) {
    ndm::core::g_vm = vm;
    return JNI_VERSION_1_6;
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_neo_ndm_NativeEngineBridge_engineVersion(JNIEnv* env, jobject) {
    return env->NewStringUTF(ndm_engine_version());
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_shouldKeepAliveService(
    JNIEnv*, jobject, jint activeDownloads, jint mergingCount, jint ytdlpExtracting
) {
    return ndm_should_keep_alive_service(activeDownloads, mergingCount, ytdlpExtracting) != 0
        ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeManagerInit(JNIEnv* env, jobject, jstring dir) {
    return ndm_manager_init(ndm::core::from_jstring(env, dir).c_str());
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeManagerRecover(JNIEnv*, jobject) {
    return ndm_manager_recover();
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeHasRecoverableRecords(JNIEnv* env, jobject, jstring dir) {
    return ndm_manager_has_recoverable_records(ndm::core::from_jstring(env, dir).c_str()) != 0 ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeManagerShutdown(JNIEnv*, jobject) {
    ndm_manager_shutdown();
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeManagerPause(JNIEnv*, jobject, jlong id) {
    return ndm_manager_pause(id);
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeManagerResume(JNIEnv*, jobject, jlong id) {
    return ndm_manager_resume(id);
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeManagerCancel(JNIEnv*, jobject, jlong id) {
    return ndm_manager_cancel(id);
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeAdBlockLoadRules(JNIEnv* env, jobject, jstring rulesText) {
    const std::string r = ndm::core::from_jstring(env, rulesText);
    return ndm_adblock_load_rules(r.c_str());
}

extern "C" JNIEXPORT jint JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeAdBlockAppendRules(JNIEnv* env, jobject, jstring rulesText) {
    const std::string r = ndm::core::from_jstring(env, rulesText);
    return ndm_adblock_append_rules(r.c_str());
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeAdBlockShouldBlockEx(
    JNIEnv* env, jobject, jstring reqUrl, jstring pageUrl, jboolean isMainFrame
) {
    const std::string r = ndm::core::from_jstring(env, reqUrl);
    const std::string p = ndm::core::from_jstring(env, pageUrl);
    return ndm_adblock_should_block_ex(r.c_str(), p.c_str(), isMainFrame ? 1 : 0) == 1 ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_com_neo_ndm_NativeEngineBridge_nativeRegisterHost(JNIEnv* env, jobject bridgeObj, jobject appCtx) {
    if (!env || !bridgeObj || !appCtx) return;

    static jobject g_bridge_ref = nullptr;
    static jobject g_app_ctx_ref = nullptr;
    if (g_bridge_ref) env->DeleteGlobalRef(g_bridge_ref);
    if (g_app_ctx_ref) env->DeleteGlobalRef(g_app_ctx_ref);
    g_bridge_ref = env->NewGlobalRef(bridgeObj);
    g_app_ctx_ref = env->NewGlobalRef(appCtx);

    ndm::core::set_ffmpeg_hooks(
        [](const std::string& input_ts, const std::string& output_mp4) -> bool {
            ndm::core::EnvScope scope;
            if (!scope.env || !g_bridge_ref) return false;
            jclass cls = scope.env->GetObjectClass(g_bridge_ref);
            if (!cls) return false;
            jmethodID mid = scope.env->GetMethodID(cls, "ffmpegRemuxSync", "(Ljava/lang/String;Ljava/lang/String;)Z");
            if (!mid || ndm::core::clear_jni_exception(scope.env)) {
                scope.env->DeleteLocalRef(cls);
                return false;
            }
            jstring jin = scope.env->NewStringUTF(input_ts.c_str());
            jstring jout = scope.env->NewStringUTF(output_mp4.c_str());
            jboolean ok = scope.env->CallBooleanMethod(g_bridge_ref, mid, jin, jout);
            const bool had_ex = scope.env->ExceptionCheck();
            if (had_ex) {
                const std::string msg = ndm::core::take_jni_exception_message(scope.env);
                NDM_LOGE("ffmpegRemuxSync exception: %s", msg.c_str());
            }
            scope.env->DeleteLocalRef(jout);
            scope.env->DeleteLocalRef(jin);
            scope.env->DeleteLocalRef(cls);
            return !had_ex && ok == JNI_TRUE;
        },
        [](const std::string& video_path, const std::string& audio_path, const std::string& output_path) -> bool {
            ndm::core::EnvScope scope;
            if (!scope.env || !g_bridge_ref) return false;
            jclass cls = scope.env->GetObjectClass(g_bridge_ref);
            if (!cls) return false;
            jmethodID mid = scope.env->GetMethodID(cls, "ffmpegMergeVASync", "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z");
            if (!mid || ndm::core::clear_jni_exception(scope.env)) {
                scope.env->DeleteLocalRef(cls);
                return false;
            }
            jstring jv = scope.env->NewStringUTF(video_path.c_str());
            jstring ja = scope.env->NewStringUTF(audio_path.c_str());
            jstring jo = scope.env->NewStringUTF(output_path.c_str());
            jboolean ok = scope.env->CallBooleanMethod(g_bridge_ref, mid, jv, ja, jo);
            const bool had_ex = scope.env->ExceptionCheck();
            if (had_ex) {
                const std::string msg = ndm::core::take_jni_exception_message(scope.env);
                NDM_LOGE("ffmpegMergeVASync exception: %s", msg.c_str());
            }
            scope.env->DeleteLocalRef(jo);
            scope.env->DeleteLocalRef(ja);
            scope.env->DeleteLocalRef(jv);
            scope.env->DeleteLocalRef(cls);
            return !had_ex && ok == JNI_TRUE;
        }
    );

    ndm::core::set_ytdlp_download_hook(
        [](const std::string& page_url, const std::string& output_path, const std::string& user_agent, int64_t download_id, std::string& out_error) -> bool {
            ndm::core::EnvScope scope;
            if (!scope.env || !g_bridge_ref || !g_app_ctx_ref) {
                out_error = "yt-dlp host bridge unavailable";
                return false;
            }
            jclass cls = scope.env->GetObjectClass(g_bridge_ref);
            if (!cls) {
                out_error = "bridge class unavailable";
                return false;
            }
            jmethodID mid = scope.env->GetMethodID(
                cls,
                "ytdlpDownloadSync",
                "(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;J)Ljava/lang/String;"
            );
            if (!mid || ndm::core::clear_jni_exception(scope.env)) {
                scope.env->DeleteLocalRef(cls);
                out_error = "ytdlpDownloadSync method missing";
                return false;
            }
            jstring jurl = scope.env->NewStringUTF(page_url.c_str());
            jstring jout = scope.env->NewStringUTF(output_path.c_str());
            jstring jua = scope.env->NewStringUTF(user_agent.c_str());
            jstring jres = static_cast<jstring>(scope.env->CallObjectMethod(
                g_bridge_ref, mid, g_app_ctx_ref, jurl, jout, jua, static_cast<jlong>(download_id)
            ));
            const bool had_ex = scope.env->ExceptionCheck();
            if (had_ex) {
                out_error = ndm::core::take_jni_exception_message(scope.env);
                NDM_LOGE("ytdlpDownloadSync exception: %s", out_error.c_str());
            } else if (jres) {
                out_error = ndm::core::from_jstring(scope.env, jres);
                scope.env->DeleteLocalRef(jres);
            } else {
                out_error.clear();
            }
            scope.env->DeleteLocalRef(jua);
            scope.env->DeleteLocalRef(jout);
            scope.env->DeleteLocalRef(jurl);
            scope.env->DeleteLocalRef(cls);
            return !had_ex && out_error.empty();
        }
    );

    ndm::core::set_foreground_notif_hook(
        [](int32_t active_count, const std::string& title, const std::string& text, int32_t progress_pct) {
            ndm::core::EnvScope scope;
            if (!scope.env || !g_bridge_ref || !g_app_ctx_ref) return;
            jclass cls = scope.env->GetObjectClass(g_bridge_ref);
            if (!cls) return;
            jmethodID mid = scope.env->GetMethodID(
                cls,
                "updateNotificationFromNative",
                "(Landroid/content/Context;ILjava/lang/String;Ljava/lang/String;I)V"
            );
            if (!mid || ndm::core::clear_jni_exception(scope.env)) {
                scope.env->DeleteLocalRef(cls);
                return;
            }
            jstring jt = scope.env->NewStringUTF(title.c_str());
            jstring jx = scope.env->NewStringUTF(text.c_str());
            scope.env->CallVoidMethod(
                g_bridge_ref, mid, g_app_ctx_ref,
                static_cast<jint>(active_count), jt, jx, static_cast<jint>(progress_pct)
            );
            ndm::core::clear_jni_exception(scope.env);
            scope.env->DeleteLocalRef(jx);
            scope.env->DeleteLocalRef(jt);
            scope.env->DeleteLocalRef(cls);
        }
    );

    NDM_LOGI("Native host hooks registered (FFmpeg, yt-dlp, ForegroundNotif)");
}
#endif

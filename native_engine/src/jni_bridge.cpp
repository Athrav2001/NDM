#include "ndm_engine.h"

#if defined(__ANDROID__)
#include <jni.h>
#include <string>

namespace {
std::string from_java(JNIEnv* env, jstring value) {
    if (!value) return {};
    const char* chars = env->GetStringUTFChars(value, nullptr);
    if (!chars) return {};
    std::string result(chars);
    env->ReleaseStringUTFChars(value, chars);
    return result;
}
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_neo_neo_1downloader_12_NativeEngineBridge_engineVersion(JNIEnv* env, jobject) {
    return env->NewStringUTF(ndm_engine_version());
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_neo_1downloader_12_NativeEngineBridge_shouldKeepAliveService(
    JNIEnv*, jobject, jint active_downloads, jint merging_count, jint ytdlp_extracting) {
    return ndm_should_keep_alive_service(active_downloads, merging_count, ytdlp_extracting) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jboolean JNICALL
Java_com_neo_neo_1downloader_12_NativeEngineBridge_categoryAccepts(
    JNIEnv* env, jobject, jstring filename, jstring url, jstring file_types, jstring url_patterns) {
    const auto name = from_java(env, filename);
    const auto link = from_java(env, url);
    const auto types = from_java(env, file_types);
    const auto patterns = from_java(env, url_patterns);
    return ndm_category_accepts(name.c_str(), link.c_str(), types.c_str(), patterns.c_str()) == 1 ? JNI_TRUE : JNI_FALSE;
}
extern "C" JNIEXPORT jint JNICALL
Java_com_neo_neo_1downloader_12_NativeEngineBridge_perHostSettingsMatch(
    JNIEnv* env, jobject, jstring host, jstring patterns) {
    const auto host_text = from_java(env, host);
    const auto pattern_text = from_java(env, patterns);
    return ndm_per_host_settings_match(host_text.c_str(), pattern_text.c_str());
}
extern "C" JNIEXPORT void JNICALL
Java_com_neo_neo_1downloader_12_NativeEngineBridge_dispatchCompletionEvent(
    JNIEnv*, jobject, jint kind, jlong id) {
    ndm_dispatch_completion_event(kind, id);
}
#endif

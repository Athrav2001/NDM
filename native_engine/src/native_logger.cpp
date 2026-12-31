#include "ndm_engine.h"

#include <cstdio>

#if defined(__ANDROID__)
#include <android/log.h>
#endif

extern "C" {
NDM_API int32_t ndm_log_message(int32_t level, const char* tag, const char* message) {
    if (!tag || !message || level < 0 || level > 5) return -1;
#if defined(__ANDROID__)
    static constexpr int priorities[] = {ANDROID_LOG_VERBOSE, ANDROID_LOG_DEBUG, ANDROID_LOG_INFO, ANDROID_LOG_WARN, ANDROID_LOG_ERROR, ANDROID_LOG_FATAL};
    return __android_log_print(priorities[level], tag, "%s", message);
#else
    static constexpr const char* labels[] = {"VERBOSE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"};
    return std::fprintf(stderr, "%s/%s: %s\n", labels[level], tag, message) < 0 ? -2 : 0;
#endif
}
} // extern "C"

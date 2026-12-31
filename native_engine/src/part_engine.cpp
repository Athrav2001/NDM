#include "ndm_engine.h"

#include <algorithm>
#include <cctype>
#include <string>

namespace {
std::string lower_ascii(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
std::string host_of(const std::string& url) {
    auto start = url.find("://");
    start = start == std::string::npos ? 0 : start + 3;
    auto end = url.find_first_of("/:?#", start);
    auto host = lower_ascii(url.substr(start, end == std::string::npos ? std::string::npos : end - start));
    const auto at = host.rfind('@');
    if (at != std::string::npos) host.erase(0, at + 1);
    return host;
}
}

extern "C" {
NDM_API int32_t ndm_part_retry_action(int32_t error_kind, int32_t http_code, int32_t tries, int32_t max_tries) {
    if (max_tries >= 0 && tries >= max_tries) return 2;
    switch (error_kind) {
        case 1: return 0;
        case 2: return 2;
        case 3: return 1;
        case 4:
            if (http_code == 401 || http_code == 403 || http_code == 404 || http_code == 410) return tries <= 1 ? 1 : 2;
            return 1;
        case 5: return 1;
        default: return 2;
    }
}

NDM_API int32_t ndm_part_validate_response(int32_t strict_mode, int64_t expected_length, int64_t actual_length,
    int32_t has_content_range, int64_t range_start, int64_t requested_start) {
    if (expected_length == actual_length) return 0;
    if (!strict_mode) return 0;
    return has_content_range && range_start == requested_start ? 0 : -1;
}

NDM_API int64_t ndm_googlevideo_chunk_end(const char* url, int64_t current, int64_t part_to, int32_t blind_part) {
    if (blind_part) return -1;
    if (!url || current < 0 || part_to < current) return -2;
    const auto host = host_of(url);
    constexpr char suffix[] = ".googlevideo.com";
    constexpr size_t suffix_length = sizeof(suffix) - 1;
    if (host != "googlevideo.com" && (host.size() <= suffix_length || host.compare(host.size() - suffix_length, suffix_length, suffix) != 0)) return part_to;
    constexpr int64_t chunk = 10LL * 1024LL * 1024LL;
    const int64_t max_end = current > INT64_MAX - (chunk - 1) ? INT64_MAX : current + chunk - 1;
    return std::min(max_end, part_to);
}
} // extern "C"

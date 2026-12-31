#include "ndm_engine.h"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <sstream>
#include <string>
#include <unordered_map>

namespace {
std::string lower(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
std::string trim_value(std::string value) {
    const auto first = value.find_first_not_of(" \t\r\n");
    if (first == std::string::npos) return {};
    const auto last = value.find_last_not_of(" \t\r\n");
    return value.substr(first, last - first + 1);
}
}

extern "C" {
NDM_API int32_t ndm_http_response_info(int32_t status_code, const char* request_url, const char* response_headers_lines,
    int32_t* is_success, int64_t* content_length, int64_t* total_length, int32_t* resume_support,
    int32_t* requires_auth, int32_t* require_basic_auth, int32_t* is_web_page, char* filename, size_t filename_capacity) {
    if (!request_url || !is_success || !content_length || !total_length || !resume_support ||
        !requires_auth || !require_basic_auth || !is_web_page || !filename || filename_capacity == 0) return -1;
    std::unordered_map<std::string, std::string> headers;
    std::istringstream lines(response_headers_lines ? response_headers_lines : "");
    std::string line;
    while (std::getline(lines, line)) {
        const auto colon = line.find(':');
        if (colon == std::string::npos || colon == 0) continue;
        headers[lower(trim_value(line.substr(0, colon)))] = trim_value(line.substr(colon + 1));
    }
    *is_success = status_code >= 200 && status_code <= 299;
    *requires_auth = status_code == 401;
    const auto auth = lower(headers["www-authenticate"]);
    *require_basic_auth = *requires_auth && auth.find("basic") != std::string::npos;
    int64_t parsed_length = -1;
    const auto length = headers.find("content-length");
    if (length != headers.end()) {
        char* end = nullptr;
        const long long value = std::strtoll(length->second.c_str(), &end, 10);
        if (end && *end == '\0' && value >= 0) parsed_length = value;
    }
    *content_length = parsed_length;
    int64_t range_start = -1, range_end = -1, range_total = -1;
    bool valid_range = false;
    const auto range = headers.find("content-range");
    if (range != headers.end()) valid_range = ndm_parse_content_range(range->second.c_str(), &range_start, &range_end, &range_total) == 0;
    *total_length = parsed_length < 0 ? -1 : ((status_code == 206 && valid_range && range_total >= 0) ? range_total : parsed_length);
    *resume_support = status_code == 206 && parsed_length >= 0 && valid_range && range_total >= 0;
    const auto content_type = lower(headers["content-type"]);
    *is_web_page = content_type.find("text/html") != std::string::npos;

    std::string name;
    const auto disposition = headers.find("content-disposition");
    if (disposition != headers.end()) {
        char extracted[4096]{};
        if (ndm_extract_filename_from_disposition(disposition->second.c_str(), extracted, sizeof(extracted)) == 1) name = extracted;
    }
    if (name.empty()) {
        std::string url(request_url);
        const auto query = url.find_first_of("?#");
        if (query != std::string::npos) url.resize(query);
        const auto slash = url.find_last_of('/');
        name = slash == std::string::npos ? url : url.substr(slash + 1);
    }
    if (*is_web_page && !name.empty()) {
        const auto dot = name.find_last_of('.');
        if (dot == std::string::npos) name += ".html";
        else name.replace(dot + 1, std::string::npos, "html");
    }
    if (name.size() + 1 > filename_capacity) return -2;
    std::copy(name.begin(), name.end(), filename);
    filename[name.size()] = '\0';
    return 0;
}
} // extern "C"

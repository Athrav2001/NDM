#include "ndm_categories.hpp"
#include "ndm_engine.h"

#include <algorithm>
#include <fstream>
#include <mutex>
#include <sstream>

namespace {
std::mutex g_completion_mutex;
ndm_completion_callback g_completion_callback = nullptr;
void* g_completion_user_data = nullptr;
std::vector<std::string> lines(const char* input) {
    std::vector<std::string> result;
    std::istringstream stream(input ? input : "");
    std::string line;
    while (std::getline(stream, line)) if (!line.empty()) result.push_back(std::move(line));
    return result;
}
}

extern "C" {
NDM_API int32_t ndm_categories_validate_json(const char* json) {
    if (!json) return -1;
    try { (void)ndm::parse_categories_json(json); return 0; } catch (...) { return -2; }
}
NDM_API int32_t ndm_categories_write_json(const char* path, const char* json) {
    if (!path || !*path || !json) return -1;
    try {
        const auto canonical = ndm::serialize_categories_json(ndm::parse_categories_json(json));
        return ndm_atomic_write_file(path, reinterpret_cast<const uint8_t*>(canonical.data()), canonical.size());
    } catch (...) { return -2; }
}
NDM_API int32_t ndm_categories_read_json(const char* path, char* output, size_t capacity) {
    if (!path || !*path || !output || capacity == 0) return -1;
    std::ifstream file(path, std::ios::binary);
    if (!file) return -2;
    try {
        std::ostringstream data; data << file.rdbuf();
        const auto serialized = ndm::serialize_categories_json(ndm::parse_categories_json(data.str()));
        if (serialized.size() + 1 > capacity) return -static_cast<int32_t>(serialized.size() + 1);
        std::copy(serialized.begin(), serialized.end(), output);
        output[serialized.size()] = '\0';
        return static_cast<int32_t>(serialized.size());
    } catch (...) { return -3; }
}
NDM_API int32_t ndm_category_accepts(const char* filename, const char* url,
    const char* file_types_lines, const char* url_patterns_lines) {
    if (!filename || !url) return -1;
    ndm::Category category;
    category.accepted_file_types = lines(file_types_lines);
    category.accepted_url_patterns = lines(url_patterns_lines);
    return category.accept_file_name(filename) && category.accept_url(url) ? 1 : 0;
}
NDM_API int32_t ndm_per_host_settings_match(const char* host, const char* patterns) {
    if (!host) return -1;
    const auto values = lines(patterns);
    int32_t best_index = -1;
    size_t best_wildcards = static_cast<size_t>(-1);
    for (size_t index = 0; index < values.size() && index <= static_cast<size_t>(INT32_MAX); ++index) {
        if (ndm_wildcard_match(host, values[index].c_str()) != 1) continue;
        const auto wildcards = static_cast<size_t>(std::count(values[index].begin(), values[index].end(), '*'));
        if (wildcards < best_wildcards) { best_wildcards = wildcards; best_index = static_cast<int32_t>(index); }
    }
    return best_index;
}
NDM_API void ndm_set_completion_callback(ndm_completion_callback callback, void* user_data) {
    std::lock_guard<std::mutex> lock(g_completion_mutex);
    g_completion_callback = callback;
    g_completion_user_data = user_data;
}
NDM_API void ndm_dispatch_completion_event(int32_t kind, int64_t id) {
    ndm_completion_callback callback = nullptr;
    void* user_data = nullptr;
    { std::lock_guard<std::mutex> lock(g_completion_mutex); callback = g_completion_callback; user_data = g_completion_user_data; }
    if (callback && kind >= 1 && kind <= 3) callback(kind, id, user_data);
}
}

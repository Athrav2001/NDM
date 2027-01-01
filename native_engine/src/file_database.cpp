#include "ndm_database.hpp"

#include <filesystem>
#include <mutex>
#include <string>
#include <vector>

namespace {
std::mutex g_db_mutex;
std::filesystem::path record_path(const char* folder, int64_t id) {
    return std::filesystem::path(folder) / (std::to_string(id) + ".json");
}
}

extern "C" {
NDM_API int32_t ndm_db_write_record(const char* folder, int64_t id, const uint8_t* data, size_t length) {
    if (!folder || !*folder || id < 0 || (!data && length != 0)) return -1;
    std::error_code ec;
    std::filesystem::create_directories(folder, ec);
    if (ec) return -2;
    const auto path = record_path(folder, id).string();
    std::lock_guard<std::mutex> lock(g_db_mutex);
    return ndm_atomic_write_file(path.c_str(), data, length);
}

NDM_API int64_t ndm_db_read_record(const char* folder, int64_t id, uint8_t* out, size_t capacity) {
    if (!folder || !*folder || id < 0) return -1;
    const auto path = record_path(folder, id).string();
    std::lock_guard<std::mutex> lock(g_db_mutex);
    return ndm_read_file(path.c_str(), out, capacity);
}

NDM_API int32_t ndm_db_remove_record(const char* folder, int64_t id) {
    if (!folder || !*folder || id < 0) return -1;
    std::error_code ec;
    const bool removed = std::filesystem::remove(record_path(folder, id), ec);
    return ec ? -2 : (removed ? 1 : 0);
}

NDM_API int32_t ndm_db_list_ids(const char* folder, int64_t* ids, int32_t capacity) {
    if (!folder || !*folder || capacity < 0 || (capacity > 0 && !ids)) return -1;
    std::vector<int64_t> found;
    std::error_code ec;
    if (!std::filesystem::exists(folder, ec)) return ec ? -2 : 0;
    for (std::filesystem::directory_iterator it(folder, ec), end; !ec && it != end; it.increment(ec)) {
        if (!it->is_regular_file(ec) || ec || it->path().extension() != ".json") continue;
        const std::string stem = it->path().stem().string();
        try {
            size_t used = 0;
            const auto id = std::stoll(stem, &used);
            if (used == stem.size() && id >= 0) found.push_back(id);
        } catch (...) {}
    }
    if (ec) return -3;
    std::sort(found.begin(), found.end());
    if (!ids && capacity == 0) return static_cast<int32_t>(found.size());
    if (static_cast<int64_t>(found.size()) > capacity) return -static_cast<int32_t>(found.size());
    if (!found.empty()) std::copy(found.begin(), found.end(), ids);
    return static_cast<int32_t>(found.size());
}

NDM_API int64_t ndm_db_last_id(const char* folder) {
    if (!folder || !*folder) return -1;
    std::error_code ec;
    if (!std::filesystem::exists(folder, ec)) return ec ? -1 : -1;
    int64_t last = -1;
    for (std::filesystem::directory_iterator it(folder, ec), end; !ec && it != end; it.increment(ec)) {
        if (!it->is_regular_file(ec) || ec || it->path().extension() != ".json") continue;
        try { const int64_t id = static_cast<int64_t>(std::stoll(it->path().stem().string())); if (id >= 0) last = std::max(last, id); } catch (...) {}
    }
    return ec ? -1 : last;
}
} // extern "C"

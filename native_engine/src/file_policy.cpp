#include "ndm_engine.h"

#include <filesystem>
#include <fcntl.h>
#include <unistd.h>
#include <sys/statvfs.h>
#include <string>
#include <cstring>
#include <algorithm>
#include <climits>

extern "C" {
NDM_API int32_t ndm_path_is_duplicate(const char* target_path, const char* folder, const char* filename) {
    if (!target_path || !folder || !filename) return 0;
    std::error_code ec;
    const auto target = std::filesystem::path(target_path).lexically_normal();
    const auto candidate = (std::filesystem::path(folder) / filename).lexically_normal();
    return target == candidate ? 1 : 0;
}

NDM_API int32_t ndm_duplicate_strategy_or_default(int32_t strategy) {
    if (strategy == -1) return 0;
    return strategy >= 0 && strategy <= 2 ? strategy : -1;
}

NDM_API int32_t ndm_create_sparse_file(const char* path) {
    if (!path || !*path) return -1;
    const int fd = ::open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0666);
    if (fd < 0) return 0;
    return ::close(fd) == 0 ? 1 : 0;
}

NDM_API int32_t ndm_can_create_sparse_file(const char* path) {
    (void)path;
    return 1; // Android does not expose a reliable capability probe; OG returns true.
}

NDM_API int32_t ndm_get_extension(const char* filename, char* out, size_t capacity) {
    if (!filename || !out || capacity == 0) return -1;
    const std::string name(filename);
    const auto dot = name.find_last_of('.');
    if (dot == std::string::npos || dot + 1 >= name.size()) { out[0] = '\0'; return 0; }
    const std::string extension = name.substr(dot + 1);
    if (extension.size() + 1 > capacity) return -2;
    std::memcpy(out, extension.c_str(), extension.size() + 1);
    return 1;
}

NDM_API int32_t ndm_numbered_candidate(const char* path, int64_t index, char* out, size_t capacity) {
    if (!path || !out || capacity == 0 || index < 1) return -1;
    const std::filesystem::path original(path);
    const auto extension = original.extension().string();
    const auto stem = original.stem().string();
    const auto parent = original.parent_path();
    const auto candidate = parent / (stem + "_" + std::to_string(index) + extension);
    const std::string value = candidate.string();
    if (value.size() + 1 > capacity) return -2;
    std::copy(value.c_str(), value.c_str() + value.size() + 1, out);
    return std::filesystem::exists(candidate) ? 0 : 1;
}

NDM_API int64_t ndm_disk_remaining_bytes(const char* path) {
    if (!path || !*path) return -1;
    struct statvfs info{};
    if (::statvfs(path, &info) != 0) return -1;
    const auto block_size = info.f_frsize ? info.f_frsize : info.f_bsize;
    if (block_size && info.f_bavail > static_cast<fsblkcnt_t>(INT64_MAX / block_size)) return INT64_MAX;
    return static_cast<int64_t>(info.f_bavail * block_size);
}

NDM_API int32_t ndm_swap_i64(int64_t* values, int32_t count, int32_t first, int32_t second) {
    if (!values || count < 0 || first < 0 || second < 0 || first >= count || second >= count) return -1;
    std::swap(values[first], values[second]);
    return 0;
}

NDM_API int64_t ndm_interval_next_deadline_ms(int64_t now_ms, int64_t interval_ms) {
    if (interval_ms <= 0 || now_ms > INT64_MAX - interval_ms) return -1;
    return now_ms + interval_ms;
}
} // extern "C"

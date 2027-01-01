#include "ndm_engine.h"

#include <atomic>
#include <cerrno>
#include <fcntl.h>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <unistd.h>

namespace {
struct Writer { int fd = -1; int64_t offset = 0; std::mutex mutex; };
std::mutex g_mutex;
std::unordered_map<int64_t, std::shared_ptr<Writer>> g_writers;
std::atomic<int64_t> g_next_handle{1};
std::shared_ptr<Writer> find_writer(int64_t handle) {
    std::lock_guard<std::mutex> lock(g_mutex);
    auto it = g_writers.find(handle);
    return it == g_writers.end() ? nullptr : it->second;
}
}

extern "C" {
NDM_API int32_t ndm_dest_writer_open(const char* path, int64_t seek_position, int32_t truncate_file, int64_t* out_handle) {
    if (!path || !*path || seek_position < 0 || !out_handle) return -1;
    int flags = O_CREAT | O_RDWR | O_CLOEXEC;
    if (truncate_file) flags |= O_TRUNC;
    const int fd = ::open(path, flags, 0666);
    if (fd < 0) return -errno;
    if (truncate_file && ::ftruncate(fd, 0) != 0) { const int error = errno; ::close(fd); return -error; }
    auto writer = std::make_shared<Writer>();
    writer->fd = fd;
    writer->offset = seek_position;
    const int64_t handle = g_next_handle.fetch_add(1);
    { std::lock_guard<std::mutex> lock(g_mutex); g_writers.emplace(handle, std::move(writer)); }
    *out_handle = handle;
    return 0;
}

NDM_API int64_t ndm_dest_writer_write(int64_t handle, const uint8_t* bytes, size_t length) {
    if (!bytes && length != 0) return -1;
    auto writer = find_writer(handle);
    if (!writer) return -2;
    std::lock_guard<std::mutex> lock(writer->mutex);
    size_t written = 0;
    while (written < length) {
        const ssize_t n = ::pwrite(writer->fd, bytes + written, length - written, static_cast<off_t>(writer->offset));
        if (n < 0) { if (errno == EINTR) continue; return written ? static_cast<int64_t>(written) : -errno; }
        if (n == 0) break;
        written += static_cast<size_t>(n);
        writer->offset += n;
    }
    return static_cast<int64_t>(written);
}

NDM_API int32_t ndm_dest_writer_flush(int64_t handle) {
    auto writer = find_writer(handle);
    if (!writer) return -1;
    std::lock_guard<std::mutex> lock(writer->mutex);
    return ::fsync(writer->fd) == 0 ? 0 : -errno;
}

NDM_API int32_t ndm_dest_writer_close(int64_t handle) {
    std::shared_ptr<Writer> writer;
    { std::lock_guard<std::mutex> lock(g_mutex); auto it = g_writers.find(handle); if (it == g_writers.end()) return -1; writer = it->second; g_writers.erase(it); }
    std::lock_guard<std::mutex> lock(writer->mutex);
    if (writer->fd < 0) return 0;
    const int fd = writer->fd; writer->fd = -1;
    return ::close(fd) == 0 ? 0 : -errno;
}
} // extern "C"

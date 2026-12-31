#pragma once

#include "neo/download_monitor.hpp"
#include "neo/http_client.hpp"
#include "neo/speed_limiter.hpp"
#include "neo/storage.hpp"
#include "neo/types.hpp"
#include <atomic>
#include <functional>
#include <memory>

namespace neo {

using ProgressCallback = std::function<void(const DownloadItem& item)>;

// Executes a multi-connection HTTP download job with dynamic part splitting,
// ETag/Last-Modified resume verification, per-part retries, and speed throttling.
class HttpDownloadJob {
public:
    HttpDownloadJob(DownloadItem item,
                    const DownloadConfig& config,
                    std::shared_ptr<HttpClient> http_client,
                    std::shared_ptr<DownloadStorage> storage,
                    std::shared_ptr<DownloadMonitor> monitor,
                    std::shared_ptr<SpeedLimiter> global_limiter,
                    ProgressCallback on_update = nullptr);

    // Blocking execution — call from a worker thread.
    // Returns final updated DownloadItem.
    DownloadItem run();

    // Cooperative pause/cancel from any thread.
    void pause();
    void cancel();

    [[nodiscard]] int64_t id() const { return item_.id; }

private:
    bool probe_metadata();
    bool prepare_file(const std::string& path, int64_t size);
    bool download_single_stream(const std::string& dest_path);
    bool download_multipart(const std::string& dest_path);
    void persist_state(bool save_parts = true);

    DownloadItem item_;
    DownloadConfig config_;
    std::shared_ptr<HttpClient> http_;
    std::shared_ptr<DownloadStorage> storage_;
    std::shared_ptr<DownloadMonitor> monitor_;
    std::shared_ptr<SpeedLimiter> global_limiter_;
    std::shared_ptr<SpeedLimiter> item_limiter_;
    ProgressCallback on_update_;

    std::atomic<bool> pause_requested_{false};
    std::atomic<bool> cancel_requested_{false};
    std::mutex state_mutex_;
};

} // namespace neo

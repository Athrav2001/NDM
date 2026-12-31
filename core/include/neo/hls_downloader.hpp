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

// Optional platform hook (e.g., FFmpegKit on Android) to remux concatenated segments to .mp4.
// Returns true on success.
using HlsRemuxCallback = std::function<bool(const std::string& input_ts_path,
                                            const std::string& output_mp4_path)>;

// Executes an HLS (.m3u8) download:
// 1. Fetches master/media playlist
// 2. Downloads #EXT-X-MAP init segment (if present) and all media segments concurrently
// 3. Concatenates segments in order and optionally invokes remux callback to produce .mp4
class HlsDownloadJob {
public:
    HlsDownloadJob(DownloadItem item,
                   const DownloadConfig& config,
                   std::shared_ptr<HttpClient> http_client,
                   std::shared_ptr<DownloadStorage> storage,
                   std::shared_ptr<DownloadMonitor> monitor,
                   std::shared_ptr<SpeedLimiter> global_limiter,
                   std::function<void(const DownloadItem&)> on_update = nullptr,
                   HlsRemuxCallback remux_cb = nullptr);

    DownloadItem run();
    void pause();
    void cancel();

    [[nodiscard]] int64_t id() const { return item_.id; }

private:
    DownloadItem item_;
    DownloadConfig config_;
    std::shared_ptr<HttpClient> http_;
    std::shared_ptr<DownloadStorage> storage_;
    std::shared_ptr<DownloadMonitor> monitor_;
    std::shared_ptr<SpeedLimiter> global_limiter_;
    std::shared_ptr<SpeedLimiter> item_limiter_;
    std::function<void(const DownloadItem&)> on_update_;
    HlsRemuxCallback remux_cb_;

    std::atomic<bool> pause_requested_{false};
    std::atomic<bool> cancel_requested_{false};
    std::mutex state_mutex_;
};

} // namespace neo

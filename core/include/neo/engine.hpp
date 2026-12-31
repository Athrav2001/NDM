#pragma once

#include "neo/adblock_engine.hpp"
#include "neo/download_monitor.hpp"
#include "neo/hls_downloader.hpp"
#include "neo/http_client.hpp"
#include "neo/http_downloader.hpp"
#include "neo/queue_manager.hpp"
#include "neo/speed_limiter.hpp"
#include "neo/storage.hpp"
#include "neo/types.hpp"
#include <condition_variable>
#include <map>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

namespace neo {

// High-level facade coordinating downloads, persistence, queues, speed limits, monitoring, and AdBlock.
class NeoEngine {
public:
    NeoEngine(std::string storage_dir,
              std::shared_ptr<HttpClient> http_client,
              DownloadConfig config = {},
              HlsRemuxCallback hls_remux_cb = nullptr);
    ~NeoEngine();

    NeoEngine(const NeoEngine&) = delete;
    NeoEngine& operator=(const NeoEngine&) = delete;

    // Adds a new download and optionally starts it immediately. Returns the assigned ID.
    int64_t add_download(const std::string& url,
                         const std::string& folder,
                         const std::string& name = "",
                         const std::string& queue_name = "default",
                         int thread_count = 0,
                         const std::map<std::string, std::string>& headers = {},
                         bool auto_start = true);

    bool start_download(int64_t id);
    bool pause_download(int64_t id);
    bool cancel_download(int64_t id);
    bool remove_download(int64_t id, bool delete_file = false);

    void pause_all();
    void set_global_speed_limit(int64_t bytes_per_sec);
    [[nodiscard]] int64_t global_speed_limit() const;

    [[nodiscard]] std::optional<DownloadSnapshot> get_snapshot(int64_t id) const;
    [[nodiscard]] std::vector<DownloadSnapshot> get_all_snapshots() const;
    [[nodiscard]] std::string snapshots_as_json() const;

    AdBlockEngine& adblock() { return adblock_; }
    QueueManager& queues() { return queues_; }
    DownloadMonitor& monitor() { return *monitor_; }
    [[nodiscard]] const DownloadConfig& config() const { return config_; }

    // Waits until no active worker threads remain (useful for CLI/tests).
    void wait_idle();

private:
    struct ActiveJob {
        std::shared_ptr<HttpDownloadJob> http_job;
        std::shared_ptr<HlsDownloadJob> hls_job;
        std::thread worker;
    };

    void load_persisted();
    void persist_all_locked();
    void on_job_update(const DownloadItem& updated);
    void schedule_pending();
    void cleanup_finished_jobs();

    DownloadConfig config_;
    std::shared_ptr<HttpClient> http_;
    std::shared_ptr<DownloadStorage> storage_;
    std::shared_ptr<DownloadMonitor> monitor_;
    std::shared_ptr<SpeedLimiter> global_limiter_;
    HlsRemuxCallback hls_remux_cb_;

    AdBlockEngine adblock_;
    QueueManager queues_;

    mutable std::mutex mutex_;
    std::condition_variable idle_cv_;
    std::map<int64_t, DownloadItem> items_;
    std::map<int64_t, std::shared_ptr<ActiveJob>> active_jobs_;
    int64_t next_id_ = 1;
    std::atomic<bool> shutting_down_{false};
};

} // namespace neo

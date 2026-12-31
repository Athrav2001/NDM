#pragma once

#include "neo/types.hpp"
#include <chrono>
#include <cstdint>
#include <deque>
#include <map>
#include <mutex>
#include <optional>
#include <vector>

namespace neo {

// Tracks instantaneous & smoothed download speeds, progress %, and ETA for all items.
class DownloadMonitor {
public:
    explicit DownloadMonitor(int64_t window_ms = 2000);

    void update_item(const DownloadItem& item);
    void record_bytes(int64_t download_id, int64_t delta_bytes);
    void remove_item(int64_t download_id);

    std::optional<DownloadSnapshot> snapshot(int64_t download_id) const;
    std::vector<DownloadSnapshot> all_snapshots() const;

private:
    struct Sample {
        std::chrono::steady_clock::time_point time;
        int64_t bytes = 0;
    };

    struct Entry {
        DownloadItem item;
        std::deque<Sample> samples;
    };

    double compute_speed_bps(const Entry& entry, std::chrono::steady_clock::time_point now) const;

    int64_t window_ms_;
    mutable std::mutex mutex_;
    std::map<int64_t, Entry> entries_;
};

} // namespace neo

#include "neo/download_monitor.hpp"

#include <algorithm>

namespace neo {

DownloadMonitor::DownloadMonitor(int64_t window_ms)
    : window_ms_(std::max<int64_t>(250, window_ms)) {}

void DownloadMonitor::update_item(const DownloadItem& item) {
    std::lock_guard<std::mutex> lock(mutex_);
    auto& entry = entries_[item.id];
    entry.item = item;
    if (item.status != DownloadStatus::Downloading) {
        entry.samples.clear();
    }
}

void DownloadMonitor::record_bytes(int64_t download_id, int64_t delta_bytes) {
    if (delta_bytes <= 0) return;
    auto now = std::chrono::steady_clock::now();
    std::lock_guard<std::mutex> lock(mutex_);
    auto& entry = entries_[download_id];
    entry.samples.push_back(Sample{now, delta_bytes});
    auto cutoff = now - std::chrono::milliseconds(window_ms_);
    while (!entry.samples.empty() && entry.samples.front().time < cutoff) {
        entry.samples.pop_front();
    }
}

void DownloadMonitor::remove_item(int64_t download_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    entries_.erase(download_id);
}

double DownloadMonitor::compute_speed_bps(const Entry& entry,
                                          std::chrono::steady_clock::time_point now) const {
    if (entry.item.status != DownloadStatus::Downloading || entry.samples.empty()) {
        return 0.0;
    }
    auto cutoff = now - std::chrono::milliseconds(window_ms_);
    int64_t bytes = 0;
    auto earliest = now;
    for (const auto& s : entry.samples) {
        if (s.time >= cutoff) {
            bytes += s.bytes;
            if (s.time < earliest) earliest = s.time;
        }
    }
    double elapsed_sec = std::chrono::duration<double>(now - earliest).count();
    if (elapsed_sec < 0.05) elapsed_sec = 0.05;
    return static_cast<double>(bytes) / elapsed_sec;
}

std::optional<DownloadSnapshot> DownloadMonitor::snapshot(int64_t download_id) const {
    auto now = std::chrono::steady_clock::now();
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = entries_.find(download_id);
    if (it == entries_.end()) return std::nullopt;

    const auto& entry = it->second;
    const auto& item = entry.item;

    DownloadSnapshot snap;
    snap.id = item.id;
    snap.name = item.name;
    snap.url = item.url;
    snap.kind = item.kind;
    snap.status = item.status;
    snap.content_length = item.content_length;
    snap.downloaded_bytes = item.downloaded_bytes;
    snap.speed_bytes_per_sec = compute_speed_bps(entry, now);
    snap.queue_name = item.queue_name;
    snap.error_message = item.error_message;
    snap.parts = item.parts;
    snap.total_parts = static_cast<int>(item.parts.size());

    int active = 0;
    for (const auto& p : item.parts) {
        if (p.status == "downloading") ++active;
    }
    snap.active_parts = active;

    if (item.content_length > 0) {
        snap.progress_percent = std::min(
            100.0, (static_cast<double>(item.downloaded_bytes) * 100.0) / static_cast<double>(item.content_length));
        if (snap.speed_bytes_per_sec > 1.0 && item.content_length > item.downloaded_bytes) {
            snap.eta_seconds = static_cast<int64_t>(
                static_cast<double>(item.content_length - item.downloaded_bytes) / snap.speed_bytes_per_sec);
        }
    } else if (item.status == DownloadStatus::Completed) {
        snap.progress_percent = 100.0;
        snap.eta_seconds = 0;
    }
    return snap;
}

std::vector<DownloadSnapshot> DownloadMonitor::all_snapshots() const {
    auto now = std::chrono::steady_clock::now();
    std::lock_guard<std::mutex> lock(mutex_);
    std::vector<DownloadSnapshot> out;
    out.reserve(entries_.size());
    for (const auto& [id, entry] : entries_) {
        const auto& item = entry.item;
        DownloadSnapshot snap;
        snap.id = item.id;
        snap.name = item.name;
        snap.url = item.url;
        snap.kind = item.kind;
        snap.status = item.status;
        snap.content_length = item.content_length;
        snap.downloaded_bytes = item.downloaded_bytes;
        snap.speed_bytes_per_sec = compute_speed_bps(entry, now);
        snap.queue_name = item.queue_name;
        snap.error_message = item.error_message;
        snap.parts = item.parts;
        snap.total_parts = static_cast<int>(item.parts.size());
        int active = 0;
        for (const auto& p : item.parts) {
            if (p.status == "downloading") ++active;
        }
        snap.active_parts = active;
        if (item.content_length > 0) {
            snap.progress_percent = std::min(
                100.0, (static_cast<double>(item.downloaded_bytes) * 100.0) / static_cast<double>(item.content_length));
            if (snap.speed_bytes_per_sec > 1.0 && item.content_length > item.downloaded_bytes) {
                snap.eta_seconds = static_cast<int64_t>(
                    static_cast<double>(item.content_length - item.downloaded_bytes) / snap.speed_bytes_per_sec);
            }
        } else if (item.status == DownloadStatus::Completed) {
            snap.progress_percent = 100.0;
            snap.eta_seconds = 0;
        }
        out.push_back(std::move(snap));
    }
    return out;
}

} // namespace neo

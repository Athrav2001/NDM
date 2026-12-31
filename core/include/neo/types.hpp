#pragma once

#include <cstdint>
#include <map>
#include <optional>
#include <string>
#include <vector>

namespace neo {

enum class DownloadStatus {
    Added,
    Paused,
    Downloading,
    Completed,
    Failed,
    Canceled
};

enum class DownloadKind {
    Http,
    Hls
};

struct PartState {
    int id = 0;
    int64_t from = 0;
    int64_t to = -1;        // -1 means unknown/open-ended
    int64_t current = 0;    // bytes written so far relative to `from`
    bool finished = false;
    int error_count = 0;
    std::string status = "idle"; // idle, downloading, paused, completed, failed

    [[nodiscard]] int64_t length() const {
        if (to < from) return -1;
        return (to - from) + 1;
    }

    [[nodiscard]] int64_t remaining() const {
        if (to < from) return -1;
        int64_t total = (to - from) + 1;
        return total > current ? (total - current) : 0;
    }

    [[nodiscard]] int64_t next_byte_offset() const {
        return from + current;
    }
};

struct DownloadItem {
    int64_t id = 0;
    std::string url;
    std::string folder;
    std::string name;
    DownloadKind kind = DownloadKind::Http;
    DownloadStatus status = DownloadStatus::Added;
    int64_t content_length = -1;
    int64_t downloaded_bytes = 0;
    bool supports_resume = false;
    std::string etag;
    std::string last_modified;
    std::string content_type;
    std::string error_message;
    std::string queue_name = "default";
    int thread_count = 4;
    int64_t speed_limit_bytes_per_sec = 0; // 0 = unlimited
    int64_t created_at_ms = 0;
    int64_t updated_at_ms = 0;
    std::map<std::string, std::string> headers;
    std::vector<PartState> parts;
};

struct DownloadConfig {
    int default_thread_count = 4;
    int max_thread_count = 16;
    int max_retries_per_part = 5;
    int64_t min_part_size_bytes = 256 * 1024; // 256 KiB
    int64_t global_speed_limit_bps = 0;       // 0 = unlimited
    int max_concurrent_downloads = 3;
    int buffer_size_bytes = 64 * 1024;
    int connect_timeout_ms = 15000;
    int read_timeout_ms = 30000;
    bool auto_remux_hls_to_mp4 = true;
};

struct DownloadSnapshot {
    int64_t id = 0;
    std::string name;
    std::string url;
    DownloadKind kind = DownloadKind::Http;
    DownloadStatus status = DownloadStatus::Added;
    int64_t content_length = -1;
    int64_t downloaded_bytes = 0;
    double speed_bytes_per_sec = 0.0;
    int64_t eta_seconds = -1;
    double progress_percent = 0.0;
    int active_parts = 0;
    int total_parts = 0;
    std::string queue_name;
    std::string error_message;
    std::vector<PartState> parts;
};

std::string status_to_string(DownloadStatus status);
DownloadStatus status_from_string(const std::string& s);
std::string kind_to_string(DownloadKind kind);
DownloadKind kind_from_string(const std::string& s);

} // namespace neo

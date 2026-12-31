#include "neo/http_downloader.hpp"

#include "neo/filename_util.hpp"
#include "neo/part_splitter.hpp"
#include <algorithm>
#include <chrono>
#include <fcntl.h>
#include <filesystem>
#include <fstream>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>

namespace fs = std::filesystem;

namespace neo {

namespace {

int64_t now_ms() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
               std::chrono::system_clock::now().time_since_epoch())
        .count();
}

bool pwrite_all(int fd, const uint8_t* data, size_t len, int64_t offset) {
    size_t written = 0;
    while (written < len) {
        ssize_t n = ::pwrite(fd, data + written, len - written, static_cast<off_t>(offset + written));
        if (n <= 0) {
            if (errno == EINTR) continue;
            return false;
        }
        written += static_cast<size_t>(n);
    }
    return true;
}

} // namespace

HttpDownloadJob::HttpDownloadJob(DownloadItem item,
                                 const DownloadConfig& config,
                                 std::shared_ptr<HttpClient> http_client,
                                 std::shared_ptr<DownloadStorage> storage,
                                 std::shared_ptr<DownloadMonitor> monitor,
                                 std::shared_ptr<SpeedLimiter> global_limiter,
                                 ProgressCallback on_update)
    : item_(std::move(item)),
      config_(config),
      http_(std::move(http_client)),
      storage_(std::move(storage)),
      monitor_(std::move(monitor)),
      global_limiter_(std::move(global_limiter)),
      item_limiter_(std::make_shared<SpeedLimiter>(item_.speed_limit_bytes_per_sec)),
      on_update_(std::move(on_update)) {}

void HttpDownloadJob::pause() {
    pause_requested_.store(true, std::memory_order_relaxed);
}

void HttpDownloadJob::cancel() {
    cancel_requested_.store(true, std::memory_order_relaxed);
}

void HttpDownloadJob::persist_state(bool save_parts) {
    DownloadItem copy;
    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.updated_at_ms = now_ms();
        copy = item_;
    }
    if (monitor_) monitor_->update_item(copy);
    if (storage_ && save_parts && !copy.parts.empty()) {
        storage_->save_parts(copy.id, copy.parts);
    }
    if (on_update_) on_update_(copy);
}

bool HttpDownloadJob::probe_metadata() {
    HttpRequest req;
    req.method = "HEAD";
    req.url = item_.url;
    req.headers = item_.headers;
    req.connect_timeout_ms = config_.connect_timeout_ms;
    req.read_timeout_ms = config_.read_timeout_ms;

    HttpResponseMeta meta = http_->head(req, &cancel_requested_);
    if (!meta.error.empty() && meta.status_code == 0) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.error_message = meta.error;
        return false;
    }

    std::lock_guard<std::mutex> lock(state_mutex_);
    if (meta.status_code >= 200 && meta.status_code < 400) {
        // Detect if remote file changed since previous partial download.
        if (!item_.etag.empty() && !meta.etag.empty() && item_.etag != meta.etag) {
            item_.parts.clear();
            item_.downloaded_bytes = 0;
        }
        if (meta.content_length > 0) item_.content_length = meta.content_length;
        item_.supports_resume = meta.supports_ranges && (item_.content_length > 0);
        if (!meta.etag.empty()) item_.etag = meta.etag;
        if (!meta.last_modified.empty()) item_.last_modified = meta.last_modified;
        if (!meta.content_type.empty()) item_.content_type = meta.content_type;

        if (item_.name.empty()) {
            std::string cd_name = decode_content_disposition_filename(meta.content_disposition);
            if (!cd_name.empty()) {
                item_.name = sanitize_filename(cd_name);
            } else {
                item_.name = filename_from_url(
                    meta.effective_url.empty() ? item_.url : meta.effective_url);
            }
        }
        if (item_.name.find('.') == std::string::npos && !item_.content_type.empty()) {
            item_.name += extension_for_content_type(item_.content_type);
        }
        return true;
    }

    item_.error_message = "HTTP error " + std::to_string(meta.status_code);
    return false;
}

bool HttpDownloadJob::prepare_file(const std::string& path, int64_t size) {
    std::error_code ec;
    fs::path p(path);
    if (p.has_parent_path()) fs::create_directories(p.parent_path(), ec);

    int fd = ::open(path.c_str(), O_CREAT | O_RDWR, 0644);
    if (fd < 0) return false;
    bool ok = true;
    if (size > 0) {
        struct stat st{};
        if (::fstat(fd, &st) == 0 && st.st_size < size) {
            if (::ftruncate(fd, static_cast<off_t>(size)) != 0) ok = false;
        }
    }
    ::close(fd);
    return ok;
}

bool HttpDownloadJob::download_single_stream(const std::string& dest_path) {
    std::string part_path = dest_path + ".part";
    std::error_code ec;
    fs::path p(part_path);
    if (p.has_parent_path()) fs::create_directories(p.parent_path(), ec);

    int fd = ::open(part_path.c_str(), O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (fd < 0) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.error_message = "Failed to open destination file";
        return false;
    }

    HttpRequest req;
    req.method = "GET";
    req.url = item_.url;
    req.headers = item_.headers;
    req.connect_timeout_ms = config_.connect_timeout_ms;
    req.read_timeout_ms = config_.read_timeout_ms;

    int64_t written_total = 0;
    bool write_error = false;
    std::atomic<bool> stop_flag{false};

    HttpResponseMeta meta = http_->stream(
        req,
        [&](const HttpResponseMeta& hm) {
            if (hm.content_length > 0) {
                std::lock_guard<std::mutex> lock(state_mutex_);
                item_.content_length = hm.content_length;
            }
            return hm.is_ok();
        },
        [&](const uint8_t* data, size_t len) {
            if (pause_requested_.load() || cancel_requested_.load()) {
                stop_flag.store(true);
                return false;
            }
            if (global_limiter_ && !global_limiter_->acquire(static_cast<int64_t>(len), &cancel_requested_)) {
                return false;
            }
            if (item_limiter_ && !item_limiter_->acquire(static_cast<int64_t>(len), &cancel_requested_)) {
                return false;
            }
            if (!pwrite_all(fd, data, len, written_total)) {
                write_error = true;
                return false;
            }
            written_total += static_cast<int64_t>(len);
            if (monitor_) monitor_->record_bytes(item_.id, static_cast<int64_t>(len));
            {
                std::lock_guard<std::mutex> lock(state_mutex_);
                item_.downloaded_bytes = written_total;
            }
            return true;
        },
        &stop_flag);

    ::close(fd);

    if (pause_requested_.load() || cancel_requested_.load()) {
        return false;
    }
    if (write_error || !meta.is_ok()) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.error_message = write_error ? "Disk write error" :
                              (!meta.error.empty() ? meta.error : "HTTP error " + std::to_string(meta.status_code));
        return false;
    }

    fs::rename(part_path, dest_path, ec);
    if (ec) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.error_message = "Failed to finalize output file";
        return false;
    }
    return true;
}

bool HttpDownloadJob::download_multipart(const std::string& dest_path) {
    std::string part_path = dest_path + ".part";
    if (!prepare_file(part_path, item_.content_length)) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.error_message = "Failed to preallocate destination file";
        return false;
    }

    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (item_.parts.empty()) {
            int threads = item_.thread_count > 0 ? item_.thread_count : config_.default_thread_count;
            threads = std::min(threads, config_.max_thread_count);
            item_.parts = create_initial_parts(item_.content_length, threads, config_.min_part_size_bytes);
        }
        item_.downloaded_bytes = sum_downloaded_bytes(item_.parts);
    }
    persist_state(true);

    int max_workers = std::max(1, std::min(item_.thread_count > 0 ? item_.thread_count : config_.default_thread_count,
                                           config_.max_thread_count));

    std::atomic<bool> failed{false};
    std::mutex parts_mutex;
    std::vector<int> in_flight;
    std::atomic<bool> stop_flag{false};

    auto pick_or_split_part = [&]() -> int {
        std::lock_guard<std::mutex> lock(parts_mutex);
        std::lock_guard<std::mutex> slock(state_mutex_);
        for (size_t i = 0; i < item_.parts.size(); ++i) {
            auto& p = item_.parts[i];
            if (p.finished || p.error_count > config_.max_retries_per_part) continue;
            if (std::find(in_flight.begin(), in_flight.end(), p.id) == in_flight.end()) {
                p.status = "downloading";
                in_flight.push_back(p.id);
                return p.id;
            }
        }
        // Dynamic part splitting: steal half of the largest remaining part.
        auto child = split_largest_part(item_.parts, config_.min_part_size_bytes);
        if (child.has_value()) {
            item_.parts.back().status = "downloading";
            in_flight.push_back(child->id);
            return child->id;
        }
        return -1;
    };

    auto worker_fn = [&]() {
        int fd = ::open(part_path.c_str(), O_WRONLY);
        if (fd < 0) {
            failed.store(true);
            return;
        }

        while (!pause_requested_.load() && !cancel_requested_.load() && !failed.load()) {
            int part_id = pick_or_split_part();
            if (part_id < 0) break;

            int64_t range_start = 0;
            int64_t range_end = -1;
            {
                std::lock_guard<std::mutex> slock(state_mutex_);
                for (const auto& p : item_.parts) {
                    if (p.id == part_id) {
                        range_start = p.next_byte_offset();
                        range_end = p.to;
                        break;
                    }
                }
            }

            if (range_end >= 0 && range_start > range_end) {
                std::lock_guard<std::mutex> lock(parts_mutex);
                std::lock_guard<std::mutex> slock(state_mutex_);
                for (auto& p : item_.parts) {
                    if (p.id == part_id) {
                        p.finished = true;
                        p.status = "completed";
                        break;
                    }
                }
                in_flight.erase(std::remove(in_flight.begin(), in_flight.end(), part_id), in_flight.end());
                continue;
            }

            HttpRequest req;
            req.method = "GET";
            req.url = item_.url;
            req.headers = item_.headers;
            req.headers["Range"] = "bytes=" + std::to_string(range_start) + "-" +
                                   (range_end >= 0 ? std::to_string(range_end) : "");
            req.connect_timeout_ms = config_.connect_timeout_ms;
            req.read_timeout_ms = config_.read_timeout_ms;

            int64_t write_offset = range_start;
            bool disk_error = false;
            auto last_persist = std::chrono::steady_clock::now();

            HttpResponseMeta meta = http_->stream(
                req,
                nullptr,
                [&](const uint8_t* data, size_t len) {
                    if (pause_requested_.load() || cancel_requested_.load() || failed.load()) {
                        stop_flag.store(true);
                        return false;
                    }
                    int64_t allowed_len = static_cast<int64_t>(len);
                    {
                        std::lock_guard<std::mutex> slock(state_mutex_);
                        for (const auto& p : item_.parts) {
                            if (p.id == part_id && p.to >= 0) {
                                int64_t max_pos = p.to + 1;
                                if (write_offset + allowed_len > max_pos) {
                                    allowed_len = std::max<int64_t>(0, max_pos - write_offset);
                                }
                                break;
                            }
                        }
                    }
                    if (allowed_len <= 0) return false;

                    if (global_limiter_ && !global_limiter_->acquire(allowed_len, &cancel_requested_)) {
                        return false;
                    }
                    if (item_limiter_ && !item_limiter_->acquire(allowed_len, &cancel_requested_)) {
                        return false;
                    }
                    if (!pwrite_all(fd, data, static_cast<size_t>(allowed_len), write_offset)) {
                        disk_error = true;
                        return false;
                    }
                    write_offset += allowed_len;
                    if (monitor_) monitor_->record_bytes(item_.id, allowed_len);
                    {
                        std::lock_guard<std::mutex> slock(state_mutex_);
                        for (auto& p : item_.parts) {
                            if (p.id == part_id) {
                                p.current = write_offset - p.from;
                                break;
                            }
                        }
                        item_.downloaded_bytes = sum_downloaded_bytes(item_.parts);
                    }
                    auto now = std::chrono::steady_clock::now();
                    if (std::chrono::duration_cast<std::chrono::milliseconds>(now - last_persist).count() >= 500) {
                        last_persist = now;
                        persist_state(true);
                    }
                    return true;
                },
                &stop_flag);

            {
                std::lock_guard<std::mutex> lock(parts_mutex);
                std::lock_guard<std::mutex> slock(state_mutex_);
                for (auto& p : item_.parts) {
                    if (p.id != part_id) continue;
                    if (p.to >= 0 && p.next_byte_offset() > p.to) {
                        p.finished = true;
                        p.status = "completed";
                    } else if (pause_requested_.load() || cancel_requested_.load()) {
                        p.status = "paused";
                    } else if (disk_error || !(meta.status_code == 206 || meta.status_code == 200)) {
                        p.error_count += 1;
                        p.status = "failed";
                        if (disk_error || p.error_count > config_.max_retries_per_part) {
                            item_.error_message = disk_error ? "Disk write error" :
                                (!meta.error.empty() ? meta.error : "Part HTTP error " + std::to_string(meta.status_code));
                            failed.store(true);
                        }
                    } else {
                        p.status = "idle";
                    }
                    break;
                }
                item_.downloaded_bytes = sum_downloaded_bytes(item_.parts);
                in_flight.erase(std::remove(in_flight.begin(), in_flight.end(), part_id), in_flight.end());
            }
            persist_state(true);
        }

        ::close(fd);
    };

    std::vector<std::thread> workers;
    workers.reserve(static_cast<size_t>(max_workers));
    for (int i = 0; i < max_workers; ++i) {
        workers.emplace_back(worker_fn);
    }
    for (auto& t : workers) {
        if (t.joinable()) t.join();
    }

    if (pause_requested_.load() || cancel_requested_.load() || failed.load()) {
        return false;
    }

    if (!all_parts_finished(item_.parts)) {
        std::lock_guard<std::mutex> slock(state_mutex_);
        item_.error_message = "Incomplete parts remaining";
        return false;
    }

    std::error_code ec;
    fs::rename(part_path, dest_path, ec);
    if (ec) {
        std::lock_guard<std::mutex> slock(state_mutex_);
        item_.error_message = "Failed to finalize output file";
        return false;
    }
    return true;
}

DownloadItem HttpDownloadJob::run() {
    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.status = DownloadStatus::Downloading;
        item_.error_message.clear();
    }
    persist_state(false);

    if (!probe_metadata()) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.status = cancel_requested_.load() ? DownloadStatus::Canceled :
                       (pause_requested_.load() ? DownloadStatus::Paused : DownloadStatus::Failed);
        persist_state(false);
        return item_;
    }

    std::string dest_path;
    bool use_multipart = false;
    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        dest_path = join_path(item_.folder, item_.name);
        use_multipart = item_.supports_resume && item_.content_length > 0;
    }

    bool ok = use_multipart ? download_multipart(dest_path) : download_single_stream(dest_path);

    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (ok) {
            item_.status = DownloadStatus::Completed;
            item_.error_message.clear();
            if (item_.content_length > 0) item_.downloaded_bytes = item_.content_length;
        } else if (cancel_requested_.load()) {
            item_.status = DownloadStatus::Canceled;
            std::error_code ec;
            fs::remove(dest_path + ".part", ec);
            if (storage_) storage_->remove_parts(item_.id);
        } else if (pause_requested_.load()) {
            item_.status = DownloadStatus::Paused;
        } else {
            item_.status = DownloadStatus::Failed;
        }
    }
    persist_state(!ok && !cancel_requested_.load());
    if (ok && storage_) {
        storage_->remove_parts(item_.id);
    }
    return item_;
}

} // namespace neo

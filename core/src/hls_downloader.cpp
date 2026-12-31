#include "neo/hls_downloader.hpp"

#include "neo/filename_util.hpp"
#include "neo/hls_parser.hpp"
#include <algorithm>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <thread>
#include <vector>

namespace fs = std::filesystem;

namespace neo {

namespace {

int64_t now_ms() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
               std::chrono::system_clock::now().time_since_epoch())
        .count();
}

} // namespace

HlsDownloadJob::HlsDownloadJob(DownloadItem item,
                               const DownloadConfig& config,
                               std::shared_ptr<HttpClient> http_client,
                               std::shared_ptr<DownloadStorage> storage,
                               std::shared_ptr<DownloadMonitor> monitor,
                               std::shared_ptr<SpeedLimiter> global_limiter,
                               std::function<void(const DownloadItem&)> on_update,
                               HlsRemuxCallback remux_cb)
    : item_(std::move(item)),
      config_(config),
      http_(std::move(http_client)),
      storage_(std::move(storage)),
      monitor_(std::move(monitor)),
      global_limiter_(std::move(global_limiter)),
      item_limiter_(std::make_shared<SpeedLimiter>(item_.speed_limit_bytes_per_sec)),
      on_update_(std::move(on_update)),
      remux_cb_(std::move(remux_cb)) {}

void HlsDownloadJob::pause() {
    pause_requested_.store(true, std::memory_order_relaxed);
}

void HlsDownloadJob::cancel() {
    cancel_requested_.store(true, std::memory_order_relaxed);
}

DownloadItem HlsDownloadJob::run() {
    auto emit_update = [&]() {
        DownloadItem copy;
        {
            std::lock_guard<std::mutex> lock(state_mutex_);
            item_.updated_at_ms = now_ms();
            copy = item_;
        }
        if (monitor_) monitor_->update_item(copy);
        if (on_update_) on_update_(copy);
    };

    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.status = DownloadStatus::Downloading;
        item_.error_message.clear();
        if (item_.name.empty()) {
            std::string base = filename_from_url(item_.url, "video");
            size_t dot = base.rfind('.');
            if (dot != std::string::npos) base.resize(dot);
            item_.name = sanitize_filename(base + (config_.auto_remux_hls_to_mp4 ? ".mp4" : ".ts"));
        }
    }
    emit_update();

    // 1. Fetch playlist (and resolve master playlist to highest-bandwidth variant).
    std::string playlist_url = item_.url;
    std::string playlist_text;
    HttpRequest req;
    req.url = playlist_url;
    req.headers = item_.headers;
    req.connect_timeout_ms = config_.connect_timeout_ms;
    req.read_timeout_ms = config_.read_timeout_ms;

    if (!http_->get_string(req, playlist_text, nullptr, &cancel_requested_)) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.status = cancel_requested_.load() ? DownloadStatus::Canceled :
                       (pause_requested_.load() ? DownloadStatus::Paused : DownloadStatus::Failed);
        item_.error_message = "Failed to fetch HLS playlist";
        emit_update();
        return item_;
    }

    HlsPlaylist pl = parse_hls_playlist(playlist_text, playlist_url);
    if (pl.is_master) {
        std::string best = select_best_hls_variant(pl);
        if (best.empty()) {
            std::lock_guard<std::mutex> lock(state_mutex_);
            item_.status = DownloadStatus::Failed;
            item_.error_message = "No playable variants in HLS master playlist";
            emit_update();
            return item_;
        }
        playlist_url = best;
        req.url = playlist_url;
        if (!http_->get_string(req, playlist_text, nullptr, &cancel_requested_)) {
            std::lock_guard<std::mutex> lock(state_mutex_);
            item_.status = DownloadStatus::Failed;
            item_.error_message = "Failed to fetch selected HLS variant playlist";
            emit_update();
            return item_;
        }
        pl = parse_hls_playlist(playlist_text, playlist_url);
    }

    if (pl.segments.empty()) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.status = DownloadStatus::Failed;
        item_.error_message = "HLS playlist contains no segments";
        emit_update();
        return item_;
    }

    // 2. Prepare temp directory for segments.
    std::string seg_dir = join_path(item_.folder, ".neo_hls_" + std::to_string(item_.id));
    std::error_code ec;
    fs::create_directories(seg_dir, ec);

    std::string init_path;
    if (!pl.init_map_uri.empty()) {
        init_path = join_path(seg_dir, "init.bin");
        if (!fs::exists(init_path, ec)) {
            HttpRequest ireq = req;
            ireq.url = pl.init_map_uri;
            std::ofstream out(init_path, std::ios::binary | std::ios::trunc);
            HttpResponseMeta meta = http_->stream(
                ireq, nullptr,
                [&](const uint8_t* data, size_t len) {
                    out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(len));
                    if (monitor_) monitor_->record_bytes(item_.id, static_cast<int64_t>(len));
                    return out.good() && !cancel_requested_.load() && !pause_requested_.load();
                },
                &cancel_requested_);
            out.close();
            if (!meta.is_ok()) {
                fs::remove(init_path, ec);
                std::lock_guard<std::mutex> lock(state_mutex_);
                item_.status = DownloadStatus::Failed;
                item_.error_message = "Failed to download HLS init map segment";
                emit_update();
                return item_;
            }
        }
    }

    // Track segments as parts for progress UI.
    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.parts.clear();
        item_.parts.reserve(pl.segments.size());
        for (const auto& s : pl.segments) {
            PartState p;
            p.id = s.index;
            p.from = s.index;
            p.to = s.index;
            p.status = "idle";
            item_.parts.push_back(std::move(p));
        }
        item_.content_length = -1;
    }
    emit_update();

    // 3. Download segments concurrently.
    std::atomic<size_t> next_idx{0};
    std::atomic<bool> failed{false};
    int workers_count = std::max(1, std::min(item_.thread_count > 0 ? item_.thread_count : 4,
                                             config_.max_thread_count));

    auto worker_fn = [&]() {
        while (!pause_requested_.load() && !cancel_requested_.load() && !failed.load()) {
            size_t idx = next_idx.fetch_add(1);
            if (idx >= pl.segments.size()) break;

            const auto& seg = pl.segments[idx];
            std::string out_seg = join_path(seg_dir, "seg_" + std::to_string(seg.index) + ".ts");

            // Skip already downloaded segment on resume.
            std::error_code lec;
            if (fs::exists(out_seg, lec) && fs::file_size(out_seg, lec) > 0) {
                std::lock_guard<std::mutex> lock(state_mutex_);
                item_.parts[idx].finished = true;
                item_.parts[idx].status = "completed";
                item_.downloaded_bytes += static_cast<int64_t>(fs::file_size(out_seg, lec));
                emit_update();
                continue;
            }

            {
                std::lock_guard<std::mutex> lock(state_mutex_);
                item_.parts[idx].status = "downloading";
            }

            bool ok = false;
            for (int attempt = 0; attempt <= config_.max_retries_per_part && !pause_requested_.load() && !cancel_requested_.load(); ++attempt) {
                HttpRequest sreq = req;
                sreq.url = seg.uri;
                if (seg.byte_range_length > 0 && seg.byte_range_offset >= 0) {
                    sreq.headers["Range"] = "bytes=" + std::to_string(seg.byte_range_offset) + "-" +
                                            std::to_string(seg.byte_range_offset + seg.byte_range_length - 1);
                }

                std::string tmp_seg = out_seg + ".tmp";
                std::ofstream out(tmp_seg, std::ios::binary | std::ios::trunc);
                int64_t seg_bytes = 0;

                HttpResponseMeta meta = http_->stream(
                    sreq, nullptr,
                    [&](const uint8_t* data, size_t len) {
                        if (pause_requested_.load() || cancel_requested_.load()) return false;
                        if (global_limiter_ && !global_limiter_->acquire(static_cast<int64_t>(len), &cancel_requested_)) {
                            return false;
                        }
                        if (item_limiter_ && !item_limiter_->acquire(static_cast<int64_t>(len), &cancel_requested_)) {
                            return false;
                        }
                        out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(len));
                        seg_bytes += static_cast<int64_t>(len);
                        if (monitor_) monitor_->record_bytes(item_.id, static_cast<int64_t>(len));
                        return out.good();
                    },
                    &cancel_requested_);
                out.close();

                if (meta.is_ok() && !pause_requested_.load() && !cancel_requested_.load()) {
                    fs::rename(tmp_seg, out_seg, lec);
                    if (!lec) {
                        std::lock_guard<std::mutex> lock(state_mutex_);
                        item_.parts[idx].finished = true;
                        item_.parts[idx].status = "completed";
                        item_.downloaded_bytes += seg_bytes;
                        ok = true;
                        break;
                    }
                }
                fs::remove(tmp_seg, lec);
            }

            if (!ok) {
                if (!pause_requested_.load() && !cancel_requested_.load()) {
                    std::lock_guard<std::mutex> lock(state_mutex_);
                    item_.parts[idx].status = "failed";
                    item_.error_message = "Failed to download HLS segment " + std::to_string(seg.index);
                    failed.store(true);
                }
            }
            emit_update();
        }
    };

    std::vector<std::thread> workers;
    workers.reserve(static_cast<size_t>(workers_count));
    for (int i = 0; i < workers_count; ++i) workers.emplace_back(worker_fn);
    for (auto& t : workers) {
        if (t.joinable()) t.join();
    }

    if (pause_requested_.load() || cancel_requested_.load() || failed.load()) {
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (cancel_requested_.load()) {
            item_.status = DownloadStatus::Canceled;
            fs::remove_all(seg_dir, ec);
        } else if (pause_requested_.load()) {
            item_.status = DownloadStatus::Paused;
        } else {
            item_.status = DownloadStatus::Failed;
        }
        emit_update();
        return item_;
    }

    // 4. Concatenate segments in order.
    std::string dest_path = join_path(item_.folder, item_.name);
    std::string ts_path = remux_cb_ ? (dest_path + ".concat.ts") : dest_path;
    {
        std::ofstream out(ts_path, std::ios::binary | std::ios::trunc);
        if (!out.is_open()) {
            std::lock_guard<std::mutex> lock(state_mutex_);
            item_.status = DownloadStatus::Failed;
            item_.error_message = "Failed to open HLS output file";
            emit_update();
            return item_;
        }
        auto append_file = [&](const std::string& p) {
            std::ifstream in(p, std::ios::binary);
            if (in.is_open()) out << in.rdbuf();
        };
        if (!init_path.empty()) append_file(init_path);
        for (const auto& seg : pl.segments) {
            append_file(join_path(seg_dir, "seg_" + std::to_string(seg.index) + ".ts"));
        }
        out.close();
    }

    // Optional FFmpegKit remux hook on Android.
    if (remux_cb_ && config_.auto_remux_hls_to_mp4) {
        if (remux_cb_(ts_path, dest_path)) {
            fs::remove(ts_path, ec);
        } else {
            // Keep raw concatenated .ts as fallback if remux fails.
            fs::rename(ts_path, dest_path, ec);
        }
    }

    fs::remove_all(seg_dir, ec);

    {
        std::lock_guard<std::mutex> lock(state_mutex_);
        item_.status = DownloadStatus::Completed;
        if (fs::exists(dest_path, ec)) {
            item_.content_length = static_cast<int64_t>(fs::file_size(dest_path, ec));
            item_.downloaded_bytes = item_.content_length;
        }
    }
    emit_update();
    return item_;
}

} // namespace neo

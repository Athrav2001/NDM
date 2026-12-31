#include "neo/engine.hpp"

#include "neo/filename_util.hpp"
#include "neo/json.hpp"
#include <chrono>
#include <filesystem>

namespace fs = std::filesystem;

namespace neo {

namespace {

int64_t now_ms() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
               std::chrono::system_clock::now().time_since_epoch())
        .count();
}

} // namespace

NeoEngine::NeoEngine(std::string storage_dir,
                     std::shared_ptr<HttpClient> http_client,
                     DownloadConfig config,
                     HlsRemuxCallback hls_remux_cb)
    : config_(std::move(config)),
      http_(std::move(http_client)),
      storage_(std::make_shared<DownloadStorage>(std::move(storage_dir))),
      monitor_(std::make_shared<DownloadMonitor>()),
      global_limiter_(std::make_shared<SpeedLimiter>(config_.global_speed_limit_bps)),
      hls_remux_cb_(std::move(hls_remux_cb)) {
    load_persisted();
}

NeoEngine::~NeoEngine() {
    shutting_down_.store(true);
    pause_all();
    wait_idle();
}

void NeoEngine::load_persisted() {
    std::lock_guard<std::mutex> lock(mutex_);
    next_id_ = storage_->load_next_id();
    for (const auto& q : storage_->load_queues()) {
        queues_.add_queue(q);
    }
    auto loaded = storage_->load_downloads();
    for (auto& item : loaded) {
        if (item.status == DownloadStatus::Downloading) {
            item.status = DownloadStatus::Paused;
        }
        item.parts = storage_->load_parts(item.id);
        monitor_->update_item(item);
        if (item.id >= next_id_) next_id_ = item.id + 1;
        items_[item.id] = std::move(item);
    }
}

void NeoEngine::persist_all_locked() {
    std::vector<DownloadItem> list;
    list.reserve(items_.size());
    for (const auto& [_, item] : items_) list.push_back(item);
    storage_->save_downloads(list);
    storage_->save_next_id(next_id_);
    storage_->save_queues(queues_.queues());
}

void NeoEngine::on_job_update(const DownloadItem& updated) {
    bool should_schedule = false;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        auto it = items_.find(updated.id);
        if (it != items_.end()) {
            it->second = updated;
            persist_all_locked();
        }
        if (updated.status == DownloadStatus::Completed ||
            updated.status == DownloadStatus::Paused ||
            updated.status == DownloadStatus::Failed ||
            updated.status == DownloadStatus::Canceled) {
            should_schedule = !shutting_down_.load();
        }
    }
    if (should_schedule) {
        schedule_pending();
    }
}

void NeoEngine::cleanup_finished_jobs() {
    std::vector<std::shared_ptr<ActiveJob>> finished;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        for (auto it = active_jobs_.begin(); it != active_jobs_.end();) {
            auto item_it = items_.find(it->first);
            bool done = (item_it == items_.end()) ||
                        (item_it->second.status != DownloadStatus::Downloading &&
                         item_it->second.status != DownloadStatus::Added);
            if (done) {
                finished.push_back(it->second);
                it = active_jobs_.erase(it);
            } else {
                ++it;
            }
        }
    }
    for (auto& job : finished) {
        if (job->worker.joinable() && job->worker.get_id() != std::this_thread::get_id()) {
            job->worker.join();
        }
    }
    if (active_jobs_.empty()) {
        idle_cv_.notify_all();
    }
}

int64_t NeoEngine::add_download(const std::string& url,
                                const std::string& folder,
                                const std::string& name,
                                const std::string& queue_name,
                                int thread_count,
                                const std::map<std::string, std::string>& headers,
                                bool auto_start) {
    int64_t id = 0;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        id = next_id_++;
        DownloadItem item;
        item.id = id;
        item.url = url;
        item.folder = folder;
        item.name = name.empty() ? filename_from_url(url) : sanitize_filename(name);
        item.kind = is_hls_url(url) ? DownloadKind::Hls : DownloadKind::Http;
        item.status = DownloadStatus::Added;
        item.queue_name = queue_name.empty() ? "default" : queue_name;
        item.thread_count = thread_count > 0 ? thread_count : config_.default_thread_count;
        item.headers = headers;
        item.created_at_ms = now_ms();
        item.updated_at_ms = item.created_at_ms;

        queues_.add_queue(item.queue_name);
        if (auto_start) queues_.enqueue(item.queue_name, id);
        monitor_->update_item(item);
        items_[id] = std::move(item);
        persist_all_locked();
    }

    if (auto_start) {
        start_download(id);
    }
    return id;
}

bool NeoEngine::start_download(int64_t id) {
    cleanup_finished_jobs();
    DownloadItem item_copy;
    std::shared_ptr<ActiveJob> active;

    {
        std::lock_guard<std::mutex> lock(mutex_);
        auto it = items_.find(id);
        if (it == items_.end()) return false;
        if (active_jobs_.count(id) > 0) return true;
        if (it->second.status == DownloadStatus::Completed) return true;

        if (static_cast<int>(active_jobs_.size()) >= config_.max_concurrent_downloads) {
            queues_.enqueue(it->second.queue_name, id);
            return true;
        }

        it->second.status = DownloadStatus::Downloading;
        item_copy = it->second;
        queues_.remove_download(id);

        active = std::make_shared<ActiveJob>();
        active_jobs_[id] = active;
    }

    auto update_cb = [this](const DownloadItem& updated) { on_job_update(updated); };

    if (item_copy.kind == DownloadKind::Hls) {
        active->hls_job = std::make_shared<HlsDownloadJob>(
            item_copy, config_, http_, storage_, monitor_, global_limiter_, update_cb, hls_remux_cb_);
        active->worker = std::thread([active]() {
            active->hls_job->run();
        });
    } else {
        active->http_job = std::make_shared<HttpDownloadJob>(
            item_copy, config_, http_, storage_, monitor_, global_limiter_, update_cb);
        active->worker = std::thread([active]() {
            active->http_job->run();
        });
    }
    return true;
}

bool NeoEngine::pause_download(int64_t id) {
    std::shared_ptr<ActiveJob> job;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        auto it = active_jobs_.find(id);
        if (it != active_jobs_.end()) job = it->second;
        auto item_it = items_.find(id);
        if (item_it == items_.end()) return false;
        queues_.remove_download(id);
        if (!job && item_it->second.status != DownloadStatus::Completed) {
            item_it->second.status = DownloadStatus::Paused;
            monitor_->update_item(item_it->second);
            persist_all_locked();
        }
    }
    if (job) {
        if (job->http_job) job->http_job->pause();
        if (job->hls_job) job->hls_job->pause();
    }
    return true;
}

bool NeoEngine::cancel_download(int64_t id) {
    std::shared_ptr<ActiveJob> job;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        auto it = active_jobs_.find(id);
        if (it != active_jobs_.end()) job = it->second;
        auto item_it = items_.find(id);
        if (item_it == items_.end()) return false;
        queues_.remove_download(id);
        if (!job) {
            item_it->second.status = DownloadStatus::Canceled;
            monitor_->update_item(item_it->second);
            persist_all_locked();
        }
    }
    if (job) {
        if (job->http_job) job->http_job->cancel();
        if (job->hls_job) job->hls_job->cancel();
    }
    return true;
}

bool NeoEngine::remove_download(int64_t id, bool delete_file) {
    cancel_download(id);
    std::shared_ptr<ActiveJob> job;
    std::string file_path;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        auto jit = active_jobs_.find(id);
        if (jit != active_jobs_.end()) {
            job = jit->second;
            active_jobs_.erase(jit);
        }
        auto it = items_.find(id);
        if (it != items_.end()) {
            file_path = join_path(it->second.folder, it->second.name);
            items_.erase(it);
        }
        queues_.remove_download(id);
        monitor_->remove_item(id);
        storage_->remove_parts(id);
        persist_all_locked();
    }
    if (job && job->worker.joinable() && job->worker.get_id() != std::this_thread::get_id()) {
        job->worker.join();
    }
    if (delete_file && !file_path.empty()) {
        std::error_code ec;
        fs::remove(file_path, ec);
        fs::remove(file_path + ".part", ec);
    }
    return true;
}

void NeoEngine::pause_all() {
    std::vector<int64_t> ids;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        for (const auto& [id, _] : active_jobs_) ids.push_back(id);
    }
    for (int64_t id : ids) pause_download(id);
}

void NeoEngine::set_global_speed_limit(int64_t bytes_per_sec) {
    config_.global_speed_limit_bps = bytes_per_sec;
    global_limiter_->set_limit(bytes_per_sec);
}

int64_t NeoEngine::global_speed_limit() const {
    return global_limiter_->limit();
}

std::optional<DownloadSnapshot> NeoEngine::get_snapshot(int64_t id) const {
    return monitor_->snapshot(id);
}

std::vector<DownloadSnapshot> NeoEngine::get_all_snapshots() const {
    return monitor_->all_snapshots();
}

std::string NeoEngine::snapshots_as_json() const {
    auto snaps = get_all_snapshots();
    JsonValue::Array arr;
    arr.reserve(snaps.size());
    for (const auto& s : snaps) {
        JsonValue::Object obj;
        obj["id"] = s.id;
        obj["name"] = s.name;
        obj["url"] = s.url;
        obj["kind"] = kind_to_string(s.kind);
        obj["status"] = status_to_string(s.status);
        obj["content_length"] = s.content_length;
        obj["downloaded_bytes"] = s.downloaded_bytes;
        obj["speed_bps"] = s.speed_bytes_per_sec;
        obj["eta_seconds"] = s.eta_seconds;
        obj["progress_percent"] = s.progress_percent;
        obj["active_parts"] = s.active_parts;
        obj["total_parts"] = s.total_parts;
        obj["queue_name"] = s.queue_name;
        obj["error_message"] = s.error_message;
        arr.emplace_back(std::move(obj));
    }
    return JsonValue(std::move(arr)).dump(false);
}

void NeoEngine::schedule_pending() {
    if (shutting_down_.load()) return;
    std::vector<int64_t> to_start;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        int slots = config_.max_concurrent_downloads - static_cast<int>(active_jobs_.size());
        if (slots <= 0) return;
        for (const auto& q : queues_.queues()) {
            while (slots > 0) {
                auto next = queues_.pop_next(q);
                if (!next.has_value()) break;
                to_start.push_back(*next);
                --slots;
            }
            if (slots <= 0) break;
        }
    }
    for (int64_t id : to_start) start_download(id);
}

void NeoEngine::wait_idle() {
    while (true) {
        std::vector<std::shared_ptr<ActiveJob>> jobs;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (active_jobs_.empty()) break;
            for (const auto& [_, j] : active_jobs_) jobs.push_back(j);
            active_jobs_.clear();
        }
        for (auto& j : jobs) {
            if (j->worker.joinable()) j->worker.join();
        }
    }
}

} // namespace neo

#include "ndm_core.hpp"
#include "ndm_engine.h"

#include <algorithm>
#include <atomic>
#include <charconv>
#include <chrono>
#include <cstring>
#include <filesystem>
#include <map>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace ndm::core {

// ---- KeepAliveServiceReason ----
bool should_keep_alive_service(int32_t active_downloads, int32_t merging_count, int32_t ytdlp_extracting) {
    return (active_downloads > 0 || merging_count > 0 || ytdlp_extracting > 0);
}

namespace {

enum class ItemStatus : int32_t {
    Added = 0,
    Downloading = 1,
    Paused = 2,
    Completed = 3,
    Failed = 4,
};

struct ManagedItem {
    int64_t id = 0;
    std::string kind = "http"; // "http" or "hls"
    std::string url;
    std::string page;
    std::string folder;
    std::string name;
    std::string headers_lines;
    std::string username;
    std::string password;
    std::string user_agent;
    std::string etag;
    std::string last_modified;
    std::string paired_audio_url;
    std::string paired_audio_ext;
    std::string paired_audio_headers;
    std::string error_message;
    std::string status_text;
    int64_t downloaded = 0;
    int64_t total = 0;
    int64_t speed_bps = 0;
    int64_t eta_sec = -1;
    int64_t speed_limit_bps = 0;
    int32_t threads = 8;
    int32_t max_retries = 3;
    int32_t duplicate_strategy = 0;
    bool remux_to_mp4 = true;
    bool is_missing_on_disk = false;
    ItemStatus status = ItemStatus::Added;
    std::vector<PartState> parts;
};

struct ActiveJob {
    std::shared_ptr<std::atomic_bool> cancel = std::make_shared<std::atomic_bool>(false);
    std::thread worker;
};

struct RuntimeState {
    std::mutex mutex;
    std::string storage_dir;
    std::string db_path;
    int64_t next_id = 1;
    int32_t ytdlp_extracting = 0;
    bool initialized = false;
    SpeedLimiter global_limiter{0};
    std::map<int64_t, ManagedItem> items;
    std::map<int64_t, std::shared_ptr<ActiveJob>> active_jobs;
    std::vector<std::shared_ptr<ActiveJob>> finished_jobs;
    ndm_manager_event_callback event_cb = nullptr;
    void* event_user = nullptr;

    ~RuntimeState() {
        for (auto& [_, job] : active_jobs) {
            job->cancel->store(true);
            if (job->worker.joinable() && job->worker.get_id() != std::this_thread::get_id()) {
                job->worker.join();
            }
        }
        for (auto& job : finished_jobs) {
            if (job->worker.joinable() && job->worker.get_id() != std::this_thread::get_id()) {
                job->worker.join();
            }
        }
    }
};

RuntimeState& runtime() {
    static RuntimeState state;
    return state;
}

std::string encode_item_json(const ManagedItem& it) {
    std::ostringstream oss;
    oss << "{\"id\":" << it.id
        << ",\"kind\":\"" << json_escape(it.kind)
        << "\",\"url\":\"" << json_escape(it.url)
        << "\",\"page\":\"" << json_escape(it.page)
        << "\",\"folder\":\"" << json_escape(it.folder)
        << "\",\"name\":\"" << json_escape(it.name)
        << "\",\"headers\":\"" << json_escape(it.headers_lines)
        << "\",\"user\":\"" << json_escape(it.username)
        << "\",\"pass\":\"" << json_escape(it.password)
        << "\",\"ua\":\"" << json_escape(it.user_agent)
        << "\",\"etag\":\"" << json_escape(it.etag)
        << "\",\"lastMod\":\"" << json_escape(it.last_modified)
        << "\",\"pairedAudioUrl\":\"" << json_escape(it.paired_audio_url)
        << "\",\"pairedAudioExt\":\"" << json_escape(it.paired_audio_ext)
        << "\",\"pairedAudioHeaders\":\"" << json_escape(it.paired_audio_headers)
        << "\",\"error\":\"" << json_escape(it.error_message)
        << "\",\"statusText\":\"" << json_escape(it.status_text)
        << "\",\"downloaded\":" << it.downloaded
        << ",\"total\":" << it.total
        << ",\"speedBps\":" << it.speed_bps
        << ",\"etaSec\":" << it.eta_sec
        << ",\"speedLimitBps\":" << it.speed_limit_bps
        << ",\"threads\":" << it.threads
        << ",\"retries\":" << it.max_retries
        << ",\"dupStrategy\":" << it.duplicate_strategy
        << ",\"remux\":" << (it.remux_to_mp4 ? "true" : "false")
        << ",\"missing\":" << (it.is_missing_on_disk ? "true" : "false")
        << ",\"status\":" << static_cast<int32_t>(it.status)
        << ",\"parts\":[";
    for (size_t i = 0; i < it.parts.size(); ++i) {
        if (i > 0) oss << ',';
        const auto& p = it.parts[i];
        oss << "{\"index\":" << p.index
            << ",\"start\":" << p.start_byte
            << ",\"end\":" << p.end_byte
            << ",\"downloaded\":" << p.downloaded_bytes
            << ",\"status\":" << p.status << '}';
    }
    oss << "]}";
    return oss.str();
}

std::string json_get_string(const std::string& obj, const char* key) {
    const std::string needle = std::string("\"") + key + "\":\"";
    size_t pos = obj.find(needle);
    if (pos == std::string::npos) return "";
    pos += needle.size();
    std::string out;
    bool escaped = false;
    while (pos < obj.size()) {
        const char c = obj[pos++];
        if (!escaped && c == '\\') {
            escaped = true;
            continue;
        }
        if (!escaped && c == '"') break;
        if (escaped) {
            switch (c) {
                case 'n': out.push_back('\n'); break;
                case 'r': out.push_back('\r'); break;
                case 't': out.push_back('\t'); break;
                case '"': out.push_back('"'); break;
                case '\\': out.push_back('\\'); break;
                default: out.push_back(c); break;
            }
            escaped = false;
        } else {
            out.push_back(c);
        }
    }
    return out;
}

int64_t json_get_int(const std::string& obj, const char* key, int64_t fallback) {
    const std::string needle = std::string("\"") + key + "\":";
    size_t pos = obj.find(needle);
    if (pos == std::string::npos) return fallback;
    pos += needle.size();
    while (pos < obj.size() && (obj[pos] == ' ' || obj[pos] == '\t')) ++pos;
    size_t end = pos;
    if (end < obj.size() && obj[end] == '-') ++end;
    while (end < obj.size() && obj[end] >= '0' && obj[end] <= '9') ++end;
    if (end == pos) return fallback;
    int64_t val = fallback;
    const auto res = std::from_chars(obj.data() + pos, obj.data() + end, val);
    return res.ec == std::errc{} ? val : fallback;
}

bool json_get_bool(const std::string& obj, const char* key, bool fallback) {
    const std::string needle = std::string("\"") + key + "\":";
    const size_t pos = obj.find(needle);
    if (pos == std::string::npos) return fallback;
    const size_t start = pos + needle.size();
    if (obj.compare(start, 4, "true") == 0) return true;
    if (obj.compare(start, 5, "false") == 0) return false;
    return fallback;
}

void persist_locked(RuntimeState& st) {
    if (st.db_path.empty()) return;
    std::ostringstream oss;
    oss << "[";
    bool first = true;
    for (const auto& [_, it] : st.items) {
        if (!first) oss << ',';
        first = false;
        oss << encode_item_json(it);
    }
    oss << "]";
    atomic_write_file(st.db_path, oss.str());
}

void emit_event(int32_t kind, const ManagedItem& it, int32_t active_count) {
    ndm_manager_event_callback cb = nullptr;
    void* user = nullptr;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        cb = st.event_cb;
        user = st.event_user;
    }
    if (cb) {
        cb(kind, it.id, static_cast<int32_t>(it.status), it.downloaded, it.total,
           it.error_message.empty() ? 0 : 1, user);
    }
    if (active_count >= 0) {
        const int32_t pct = (it.total > 0)
            ? static_cast<int32_t>(std::clamp<int64_t>((it.downloaded * 100) / it.total, 0, 100))
            : 0;
        if (should_keep_alive_service(active_count, 0, 0)) {
            call_foreground_notif(active_count, it.name, it.status_text, pct);
        } else {
            call_foreground_notif(0, "", "", 0);
        }
    }
}

void join_job_unlocked(std::shared_ptr<ActiveJob>& job) {
    if (!job) return;
    job->cancel->store(true);
    if (job->worker.joinable() && job->worker.get_id() != std::this_thread::get_id()) {
        job->worker.join();
    }
}

} // namespace

} // namespace ndm::core

extern "C" {

using namespace ndm::core;

NDM_API int32_t ndm_manager_init(const char* storage_dir) {
    if (!storage_dir || storage_dir[0] == '\0') return -1;
    auto& st = runtime();
    std::lock_guard<std::mutex> lock(st.mutex);
    st.storage_dir = storage_dir;
    st.db_path = st.storage_dir + "/ndm_downloads_db.json";
    std::error_code ec;
    std::filesystem::create_directories(st.storage_dir, ec);
    st.initialized = true;
    return 0;
}

NDM_API int32_t ndm_manager_recover(void) {
    auto& st = runtime();
    std::lock_guard<std::mutex> lock(st.mutex);
    if (!st.initialized) return -1;
    std::string raw;
    if (!read_entire_file(st.db_path, raw) || raw.empty()) return 0;

    st.items.clear();
    int64_t max_id = 0;
    size_t pos = 0;
    while (pos < raw.size()) {
        const size_t open = raw.find('{', pos);
        if (open == std::string::npos) break;
        const size_t close = raw.find('}', open + 1);
        if (close == std::string::npos) break;
        const std::string obj = raw.substr(open, close - open + 1);
        pos = close + 1;

        ManagedItem it;
        it.id = json_get_int(obj, "id", 0);
        if (it.id <= 0) continue;
        it.kind = json_get_string(obj, "kind");
        if (it.kind.empty()) it.kind = "http";
        it.url = json_get_string(obj, "url");
        it.page = json_get_string(obj, "page");
        it.folder = json_get_string(obj, "folder");
        it.name = json_get_string(obj, "name");
        it.headers_lines = json_get_string(obj, "headers");
        it.username = json_get_string(obj, "user");
        it.password = json_get_string(obj, "pass");
        it.user_agent = json_get_string(obj, "ua");
        it.etag = json_get_string(obj, "etag");
        it.last_modified = json_get_string(obj, "lastMod");
        it.paired_audio_url = json_get_string(obj, "pairedAudioUrl");
        it.paired_audio_ext = json_get_string(obj, "pairedAudioExt");
        it.paired_audio_headers = json_get_string(obj, "pairedAudioHeaders");
        it.error_message = json_get_string(obj, "error");
        it.status_text = json_get_string(obj, "statusText");
        it.downloaded = json_get_int(obj, "downloaded", 0);
        it.total = json_get_int(obj, "total", 0);
        it.speed_limit_bps = json_get_int(obj, "speedLimitBps", 0);
        it.threads = static_cast<int32_t>(std::clamp<int64_t>(json_get_int(obj, "threads", 8), 1, 32));
        it.max_retries = static_cast<int32_t>(std::clamp<int64_t>(json_get_int(obj, "retries", 3), 0, 15));
        it.duplicate_strategy = static_cast<int32_t>(std::clamp<int64_t>(json_get_int(obj, "dupStrategy", 0), 0, 2));
        it.remux_to_mp4 = json_get_bool(obj, "remux", true);
        it.status = static_cast<ItemStatus>(std::clamp<int64_t>(json_get_int(obj, "status", 2), 0, 4));
        if (it.status == ItemStatus::Downloading) {
            it.status = ItemStatus::Paused;
            it.status_text = "Paused";
        }
        if (it.status == ItemStatus::Completed) {
            it.is_missing_on_disk = !file_exists_on_disk(it.folder + "/" + it.name);
        }
        max_id = std::max(max_id, it.id);
        st.items[it.id] = std::move(it);
    }
    st.next_id = max_id + 1;
    return static_cast<int32_t>(st.items.size());
}

NDM_API int32_t ndm_manager_has_recoverable_records(const char* storage_dir) {
    if (!storage_dir || storage_dir[0] == '\0') return 0;
    const std::string path = std::string(storage_dir) + "/ndm_downloads_db.json";
    return (file_exists_on_disk(path) && file_size_bytes(path) > 2) ? 1 : 0;
}

NDM_API void ndm_manager_shutdown(void) {
    std::vector<std::shared_ptr<ActiveJob>> jobs;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        for (auto& [_, job] : st.active_jobs) {
            job->cancel->store(true);
            jobs.push_back(job);
        }
        st.active_jobs.clear();
        for (auto& job : st.finished_jobs) {
            jobs.push_back(job);
        }
        st.finished_jobs.clear();
        persist_locked(st);
        st.initialized = false;
    }
    for (auto& job : jobs) join_job_unlocked(job);
}

NDM_API int64_t ndm_manager_add_http(
    const char* url,
    const char* page,
    const char* folder,
    const char* name,
    const char* headers_lines,
    const char* username,
    const char* password,
    const char* user_agent,
    int32_t thread_count,
    int64_t speed_limit_bps,
    int32_t retry_count
) {
    if (!url || url[0] == '\0' || !folder || folder[0] == '\0') return -1;
    ManagedItem it;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        it.id = st.next_id++;
        it.kind = "http";
        it.url = url;
        it.page = page ? page : "";
        it.folder = folder;
        it.name = (name && name[0] != '\0') ? sanitize_filename(name) : "download.bin";
        it.headers_lines = headers_lines ? headers_lines : "";
        it.username = username ? username : "";
        it.password = password ? password : "";
        it.user_agent = user_agent ? user_agent : "";
        it.threads = std::clamp<int32_t>(thread_count > 0 ? thread_count : 8, 1, 32);
        it.speed_limit_bps = std::max<int64_t>(0, speed_limit_bps);
        it.max_retries = std::clamp<int32_t>(retry_count, 0, 15);
        it.status = ItemStatus::Added;
        it.status_text = "Added";
        st.items[it.id] = it;
        persist_locked(st);
    }
    emit_event(0, it, -1);
    return it.id;
}

NDM_API int64_t ndm_manager_add_hls(
    const char* url,
    const char* page,
    const char* folder,
    const char* name,
    const char* headers_lines,
    const char* user_agent,
    int32_t remux_to_mp4
) {
    if (!url || url[0] == '\0' || !folder || folder[0] == '\0') return -1;
    ManagedItem it;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        it.id = st.next_id++;
        it.kind = "hls";
        it.url = url;
        it.page = page ? page : "";
        it.folder = folder;
        it.name = (name && name[0] != '\0') ? sanitize_filename(name) : "stream.ts";
        it.headers_lines = headers_lines ? headers_lines : "";
        it.user_agent = user_agent ? user_agent : "";
        it.threads = 4;
        it.remux_to_mp4 = remux_to_mp4 != 0;
        it.status = ItemStatus::Added;
        it.status_text = "Added";
        st.items[it.id] = it;
        persist_locked(st);
    }
    emit_event(0, it, -1);
    return it.id;
}

NDM_API int32_t ndm_manager_set_paired_audio(
    int64_t id,
    const char* audio_url,
    const char* audio_ext,
    const char* audio_headers_lines
) {
    auto& st = runtime();
    std::lock_guard<std::mutex> lock(st.mutex);
    const auto it = st.items.find(id);
    if (it == st.items.end()) return -1;
    it->second.paired_audio_url = audio_url ? audio_url : "";
    it->second.paired_audio_ext = audio_ext ? audio_ext : "m4a";
    it->second.paired_audio_headers = audio_headers_lines ? audio_headers_lines : "";
    persist_locked(st);
    return 0;
}

NDM_API int32_t ndm_manager_start(int64_t id) {
    auto& st = runtime();
    ManagedItem snapshot;
    std::shared_ptr<ActiveJob> job;
    int32_t active_count = 0;

    {
        std::lock_guard<std::mutex> lock(st.mutex);
        const auto it = st.items.find(id);
        if (it == st.items.end()) return -1;
        if (st.active_jobs.find(id) != st.active_jobs.end()) return 0;

        it->second.status = ItemStatus::Downloading;
        it->second.status_text = "Connecting";
        it->second.error_message.clear();
        snapshot = it->second;
        job = std::make_shared<ActiveJob>();
        st.active_jobs[id] = job;
        active_count = static_cast<int32_t>(st.active_jobs.size());
        persist_locked(st);
    }

    emit_event(1, snapshot, active_count);

    job->worker = std::thread([id, snapshot, job]() {
        auto& r = runtime();
        auto progress_cb = [id, &r](const DownloadProgressSnapshot& snap) {
            ManagedItem copy;
            int32_t ac = 0;
            {
                std::lock_guard<std::mutex> lock(r.mutex);
                const auto it = r.items.find(id);
                if (it == r.items.end()) return;
                it->second.downloaded = snap.downloaded;
                if (snap.total > 0) it->second.total = snap.total;
                it->second.speed_bps = snap.speed_bps;
                it->second.eta_sec = snap.eta_sec;
                it->second.status_text = snap.status_text;
                if (!snap.parts.empty()) it->second.parts = snap.parts;
                copy = it->second;
                ac = static_cast<int32_t>(r.active_jobs.size());
            }
            emit_event(4, copy, ac);
        };

        HttpDownloadResult res;
        if (snapshot.kind == "hls") {
            HlsDownloadOptions opts;
            opts.download_id = id;
            opts.url = snapshot.url;
            opts.folder = snapshot.folder;
            opts.filename = snapshot.name;
            opts.headers = parse_header_lines(snapshot.headers_lines);
            opts.user_agent = snapshot.user_agent;
            opts.referer = snapshot.page;
            opts.threads = snapshot.threads;
            opts.duplicate_strategy = snapshot.duplicate_strategy;
            opts.remux_to_mp4 = snapshot.remux_to_mp4;
            opts.speed_limit_bps = snapshot.speed_limit_bps;
            res = run_hls_download(opts, job->cancel, progress_cb, &r.global_limiter);
        } else {
            HttpDownloadOptions opts;
            opts.download_id = id;
            opts.url = snapshot.url;
            opts.folder = snapshot.folder;
            opts.filename = snapshot.name;
            opts.headers = parse_header_lines(snapshot.headers_lines);
            opts.user_agent = snapshot.user_agent;
            opts.referer = snapshot.page;
            opts.username = snapshot.username;
            opts.password = snapshot.password;
            opts.etag = snapshot.etag;
            opts.last_modified = snapshot.last_modified;
            opts.known_size = snapshot.total;
            opts.threads = snapshot.threads;
            opts.max_retries = snapshot.max_retries;
            opts.speed_limit_bps = snapshot.speed_limit_bps;
            opts.duplicate_strategy = snapshot.duplicate_strategy;
            opts.paired_audio_url = snapshot.paired_audio_url;
            opts.paired_audio_ext = snapshot.paired_audio_ext;
            opts.paired_audio_headers = parse_header_lines(snapshot.paired_audio_headers);
            opts.existing_parts = snapshot.parts;
            res = run_http_download(opts, job->cancel, progress_cb, &r.global_limiter);
        }

        ManagedItem done_copy;
        int32_t ev_kind = 5;
        int32_t remaining_active = 0;
        {
            std::lock_guard<std::mutex> lock(r.mutex);
            r.active_jobs.erase(id);
            r.finished_jobs.push_back(job);
            remaining_active = static_cast<int32_t>(r.active_jobs.size());
            const auto it = r.items.find(id);
            if (it == r.items.end()) return;

            it->second.speed_bps = 0;
            it->second.eta_sec = -1;
            if (!res.etag.empty()) it->second.etag = res.etag;
            if (!res.last_modified.empty()) it->second.last_modified = res.last_modified;
            if (!res.parts.empty()) it->second.parts = res.parts;

            if (res.cancelled) {
                it->second.status = ItemStatus::Paused;
                it->second.status_text = "Paused";
                ev_kind = 2;
            } else if (res.ok) {
                it->second.status = ItemStatus::Completed;
                it->second.status_text = "Completed";
                it->second.name = res.final_name;
                it->second.total = res.total_bytes;
                it->second.downloaded = res.total_bytes;
                it->second.is_missing_on_disk = false;
                it->second.error_message.clear();
                ev_kind = 5;
            } else {
                it->second.status = ItemStatus::Failed;
                it->second.status_text = "Failed";
                it->second.error_message = res.error_message;
                ev_kind = 6;
            }
            done_copy = it->second;
            persist_locked(r);
        }
        emit_event(ev_kind, done_copy, remaining_active);
    });
    return 0;
}

NDM_API int32_t ndm_manager_pause(int64_t id) {
    std::shared_ptr<ActiveJob> job;
    ManagedItem copy;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        const auto jit = st.active_jobs.find(id);
        if (jit != st.active_jobs.end()) {
            job = jit->second;
            job->cancel->store(true);
        }
        const auto it = st.items.find(id);
        if (it == st.items.end()) return -1;
        it->second.status = ItemStatus::Paused;
        it->second.status_text = "Paused";
        it->second.speed_bps = 0;
        copy = it->second;
        persist_locked(st);
    }
    if (job) join_job_unlocked(job);
    emit_event(2, copy, -1);
    return 0;
}

NDM_API int32_t ndm_manager_resume(int64_t id) {
    return ndm_manager_start(id);
}

NDM_API int32_t ndm_manager_cancel(int64_t id) {
    return ndm_manager_pause(id);
}

NDM_API int32_t ndm_manager_remove(int64_t id, int32_t remove_output) {
    std::shared_ptr<ActiveJob> job;
    ManagedItem removed;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        const auto jit = st.active_jobs.find(id);
        if (jit != st.active_jobs.end()) {
            job = jit->second;
            job->cancel->store(true);
            st.active_jobs.erase(jit);
        }
        const auto it = st.items.find(id);
        if (it == st.items.end()) return -1;
        removed = it->second;
        st.items.erase(it);
        persist_locked(st);
    }
    if (job) join_job_unlocked(job);
    if (remove_output) {
        std::error_code ec;
        std::filesystem::remove(removed.folder + "/" + removed.name, ec);
        std::filesystem::remove(removed.folder + "/" + incomplete_part_filename(removed.name, removed.id), ec);
    }
    emit_event(7, removed, -1);
    return 0;
}

NDM_API void ndm_manager_set_global_speed_limit(int64_t bps) {
    runtime().global_limiter.set_limit(bps);
}

NDM_API int64_t ndm_manager_get_items_json(char* out_json, size_t capacity) {
    std::ostringstream oss;
    {
        auto& st = runtime();
        std::lock_guard<std::mutex> lock(st.mutex);
        oss << '[';
        bool first = true;
        for (const auto& [_, it] : st.items) {
            if (!first) oss << ',';
            first = false;
            oss << encode_item_json(it);
        }
        oss << ']';
    }
    const std::string data = oss.str();
    const size_t needed = data.size() + 1;
    if (!out_json || capacity == 0) return static_cast<int64_t>(needed);
    if (capacity < needed) return -static_cast<int64_t>(needed);
    std::memcpy(out_json, data.c_str(), needed);
    return static_cast<int64_t>(needed);
}

NDM_API void ndm_manager_set_event_callback(ndm_manager_event_callback callback, void* user_data) {
    auto& st = runtime();
    std::lock_guard<std::mutex> lock(st.mutex);
    st.event_cb = callback;
    st.event_user = user_data;
}

} // extern "C"

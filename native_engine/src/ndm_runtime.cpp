#include "ndm_engine.h"

#include "ndm_hls.hpp"
#include "ndm_manager.hpp"
#include "ndm_destination.hpp"
#include "ndm_queue.hpp"

#include <algorithm>
#include <atomic>
#include <charconv>
#include <chrono>
#include <condition_variable>
#include <climits>
#include <filesystem>
#include <fstream>
#include <map>
#include <memory>
#include <mutex>
#include <sstream>
#include <set>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace ndm {
namespace {
thread_local int64_t active_runtime_download_id = -1;
thread_local int64_t active_runtime_speed_limit_bps = 0;
std::atomic<uint64_t> request_sequence{1};
std::mutex callback_mutex;
ndm_manager_event_callback manager_callback = nullptr;
void* manager_callback_user = nullptr;

std::string json_escape(const std::string& value) {
    std::string out;
    out.reserve(value.size() + 2);
    for (const unsigned char c : value) {
        switch (c) {
        case '"': out += "\\\""; break;
        case '\\': out += "\\\\"; break;
        case '\b': out += "\\b"; break;
        case '\f': out += "\\f"; break;
        case '\n': out += "\\n"; break;
        case '\r': out += "\\r"; break;
        case '\t': out += "\\t"; break;
        default:
            if (c < 0x20) {
                constexpr char digits[] = "0123456789abcdef";
                out += "\\u00";
                out += digits[(c >> 4U) & 0xfU];
                out += digits[c & 0xfU];
            } else out += static_cast<char>(c);
        }
    }
    return out;
}

class JsonReader {
public:
    explicit JsonReader(std::string text) : text_(std::move(text)) {}
    std::optional<std::string> string(const std::string& key) const {
        const auto value = raw_value(key);
        if (!value || value->empty() || value->front() != '"') return std::nullopt;
        std::string out;
        for (size_t i = 1; i < value->size(); ++i) {
            const char c = (*value)[i];
            if (c == '"') return out;
            if (c != '\\') { out.push_back(c); continue; }
            if (++i >= value->size()) return std::nullopt;
            switch ((*value)[i]) {
            case '"': out.push_back('"'); break;
            case '\\': out.push_back('\\'); break;
            case '/': out.push_back('/'); break;
            case 'b': out.push_back('\b'); break;
            case 'f': out.push_back('\f'); break;
            case 'n': out.push_back('\n'); break;
            case 'r': out.push_back('\r'); break;
            case 't': out.push_back('\t'); break;
            default: return std::nullopt;
            }
        }
        return std::nullopt;
    }
    int64_t integer(const std::string& key, int64_t fallback) const {
        const auto value = raw_value(key);
        if (!value) return fallback;
        int64_t out = fallback;
        const auto result = std::from_chars(value->data(), value->data() + value->size(), out);
        return result.ec == std::errc{} ? out : fallback;
    }
    bool boolean(const std::string& key, bool fallback) const {
        const auto value = raw_value(key);
        if (!value) return fallback;
        return *value == "true" ? true : (*value == "false" ? false : fallback);
    }
private:
    std::optional<std::string> raw_value(const std::string& key) const {
        const auto marker = "\"" + key + "\"";
        auto pos = text_.find(marker);
        if (pos == std::string::npos) return std::nullopt;
        pos = text_.find(':', pos + marker.size());
        if (pos == std::string::npos) return std::nullopt;
        ++pos;
        while (pos < text_.size() && (text_[pos] == ' ' || text_[pos] == '\n' || text_[pos] == '\r' || text_[pos] == '\t')) ++pos;
        if (pos == text_.size()) return std::nullopt;
        size_t end = pos;
        if (text_[pos] == '"') {
            ++end;
            bool escaped = false;
            while (end < text_.size()) {
                if (!escaped && text_[end] == '"') return text_.substr(pos, end - pos + 1);
                if (!escaped && text_[end] == '\\') escaped = true;
                else escaped = false;
                ++end;
            }
            return std::nullopt;
        }
        while (end < text_.size() && text_[end] != ',' && text_[end] != '}' && text_[end] != '\n') ++end;
        while (end > pos && (text_[end - 1] == ' ' || text_[end - 1] == '\r' || text_[end - 1] == '\t')) --end;
        return text_.substr(pos, end - pos);
    }
    std::string text_;
};

std::string encode_item(const IDownloadItem& item) {
    std::ostringstream out;
    const auto* http = dynamic_cast<const HttpDownloadItem*>(&item);
    const auto* hls = dynamic_cast<const HLSDownloadItem*>(&item);
    out << "{\"kind\":\"" << (hls ? "hls" : "http") << "\",\"id\":" << item.id
        << ",\"url\":\"" << json_escape(item.url) << "\",\"page\":\"" << json_escape(item.page.value_or(""))
        << "\",\"folder\":\"" << json_escape(item.folder) << "\",\"name\":\"" << json_escape(item.name)
        << "\",\"length\":" << item.content_length << ",\"status\":" << static_cast<int32_t>(item.status)
        << ",\"preferred_connections\":" << item.preferred_connection_count.value_or(-1)
        << ",\"speed_limit\":" << item.speed_limit
        << ",\"checksum\":\"" << json_escape(item.file_checksum.value_or("")) << "\""
        << ",\"date_added\":" << item.date_added << ",\"started\":" << item.start_time.value_or(-1)
        << ",\"completed\":" << item.complete_time.value_or(-1);
    if (http) {
        std::string header_lines;
        for (const auto& [key, value] : http->request_headers) header_lines += key + ": " + value + "\n";
        out << ",\"headers_lines\":\"" << json_escape(header_lines) << "\""
            << ",\"user\":\"" << json_escape(http->user.value_or("")) << "\",\"pass\":\"" << json_escape(http->pass.value_or(""))
            << "\",\"agent\":\"" << json_escape(http->agent.value_or("")) << "\",\"paired_audio\":\""
            << json_escape(http->paired_audio.value_or("")) << "\",\"audio_ext\":\"" << json_escape(http->audio_ext.value_or(""))
            << "\",\"format_id\":\"" << json_escape(http->format_id.value_or(""))
            << "\",\"audio_format_id\":\"" << json_escape(http->audio_format_id.value_or(""))
            << "\",\"info_json\":\"" << json_escape(http->info_json.value_or(""))
            << "\",\"used_cookies\":" << (http->used_cookies ? "true" : "false")
            << ",\"retry_count\":" << http->retry_count
            << ",\"per_host_settings\":\"" << json_escape(http->per_host_settings) << "\""
            << ",\"use_ytdlp_fallback\":" << (http->use_yt_dlp_fallback ? "true" : "false");
    } else if (hls) {
        std::string header_lines;
        for (const auto& [key, value] : hls->request_headers) header_lines += key + ": " + value + "\n";
        out << ",\"headers_lines\":\"" << json_escape(header_lines) << "\""
            << ",\"user\":\"" << json_escape(hls->user.value_or("")) << "\",\"pass\":\"" << json_escape(hls->pass.value_or(""))
            << "\",\"agent\":\"" << json_escape(hls->agent.value_or("")) << "\",\"remux\":" << (hls->remux_to_mp4 ? "true" : "false");
    }
    return out.str() + '}';
}

std::map<std::string, std::string> parse_headers(const char* lines);

std::shared_ptr<IDownloadItem> decode_item(const std::string& text) {
    JsonReader json(text);
    const auto kind = json.string("kind").value_or("http");
    auto item = kind == "hls" ? std::static_pointer_cast<IDownloadItem>(std::make_shared<HLSDownloadItem>())
                               : std::static_pointer_cast<IDownloadItem>(std::make_shared<HttpDownloadItem>());
    item->id = json.integer("id", -1);
    item->url = json.string("url").value_or("");
    item->page = json.string("page").value_or("");
    item->folder = json.string("folder").value_or("");
    item->name = json.string("name").value_or("");
    item->content_length = json.integer("length", IDownloadItem::length_unknown);
    item->status = static_cast<DownloadStatus>(std::clamp<int64_t>(json.integer("status", 1), 0, 4));
    const auto preferred = json.integer("preferred_connections", -1);
    if (preferred > 0 && preferred <= INT32_MAX) item->preferred_connection_count = static_cast<int32_t>(preferred);
    item->speed_limit = std::max<int64_t>(0, json.integer("speed_limit", 0));
    item->file_checksum = json.string("checksum").value_or("");
    item->date_added = json.integer("date_added", 0);
    const auto started = json.integer("started", -1);
    const auto completed = json.integer("completed", -1);
    if (started >= 0) item->start_time = started;
    if (completed >= 0) item->complete_time = completed;
    if (auto http = std::dynamic_pointer_cast<HttpDownloadItem>(item)) {
        const auto header_lines = json.string("headers_lines").value_or("");
        http->request_headers = parse_headers(header_lines.c_str());
        http->user = json.string("user").value_or("");
        http->pass = json.string("pass").value_or("");
        http->agent = json.string("agent").value_or("");
        http->paired_audio = json.string("paired_audio").value_or("");
        http->audio_ext = json.string("audio_ext").value_or("");
        http->format_id = json.string("format_id").value_or("");
        http->audio_format_id = json.string("audio_format_id").value_or("");
        http->info_json = json.string("info_json").value_or("");
        http->used_cookies = json.boolean("used_cookies", false);
        http->retry_count = static_cast<int32_t>(std::clamp<int64_t>(json.integer("retry_count", 0), 0, INT32_MAX));
        http->per_host_settings = json.string("per_host_settings").value_or("");
        http->use_yt_dlp_fallback = json.boolean("use_ytdlp_fallback", false);
    }
    if (auto hls = std::dynamic_pointer_cast<HLSDownloadItem>(item)) {
        const auto header_lines = json.string("headers_lines").value_or("");
        hls->request_headers = parse_headers(header_lines.c_str());
        hls->user = json.string("user").value_or("");
        hls->pass = json.string("pass").value_or("");
        hls->agent = json.string("agent").value_or("");
        hls->remux_to_mp4 = json.boolean("remux", true);
    }
    return item;
}

std::map<std::string, std::string> parse_headers(const char* lines) {
    std::map<std::string, std::string> out;
    if (!lines) return out;
    std::istringstream stream(lines);
    std::string line;
    while (std::getline(stream, line)) {
        const auto colon = line.find(':');
        if (colon == std::string::npos || colon == 0) continue;
        auto key = line.substr(0, colon);
        auto value = line.substr(colon + 1);
        while (!value.empty() && value.front() == ' ') value.erase(value.begin());
        out[std::move(key)] = std::move(value);
    }
    return out;
}

void apply_host_settings(HttpDownloadItem& item) {
    const auto scheme = item.url.find("://");
    if (scheme == std::string::npos || item.per_host_settings.empty()) return;
    const auto host_start = scheme + 3;
    const auto host_end = item.url.find_first_of("/:?#", host_start);
    const auto host = item.url.substr(host_start, host_end == std::string::npos ? host_end : host_end - host_start);
    std::istringstream lines(item.per_host_settings);
    std::string line;
    while (std::getline(lines, line)) {
        std::istringstream fields(line);
        std::string pattern, threads, speed, retries;
        if (!std::getline(fields, pattern, '\t') || !std::getline(fields, threads, '\t') ||
            !std::getline(fields, speed, '\t') || !std::getline(fields, retries, '\t')) continue;
        if (ndm_wildcard_match(host.c_str(), pattern.c_str()) != 1) continue;
        int32_t thread_value = 0, retry_value = 0;
        int64_t speed_value = -1;
        (void)std::from_chars(threads.data(), threads.data() + threads.size(), thread_value);
        (void)std::from_chars(speed.data(), speed.data() + speed.size(), speed_value);
        (void)std::from_chars(retries.data(), retries.data() + retries.size(), retry_value);
        if (thread_value > 0) item.preferred_connection_count = std::clamp(thread_value, 1, 32);
        if (speed_value >= 0) item.speed_limit = speed_value;
        if (retry_value >= 0) item.retry_count = std::clamp(retry_value, 0, 100);
        return;
    }
}

std::string safe_filename(const char* name) {
    char buffer[4096]{};
    if (!name || ndm_sanitize_filename(name, buffer, sizeof(buffer)) != 0 || buffer[0] == '\0')
        throw std::invalid_argument("download filename is invalid");
    return buffer;
}

class RuntimeHttpClient final : public HttpDownloaderClient {
public:
    explicit RuntimeHttpClient(std::filesystem::path staging_dir) : staging_dir_(std::move(staging_dir)) {}
protected:
    HttpExchange perform(const HttpRequest& request) const override {
        const auto sequence = request_sequence.fetch_add(1);
        std::error_code ec;
        std::filesystem::create_directories(staging_dir_, ec);
        if (ec) throw std::runtime_error("cannot create HTTP temporary directory");
        const auto path = staging_dir_ / (std::to_string(sequence) + ".body");
        std::ostringstream headers;
        int64_t download_id = active_runtime_download_id;
        int64_t speed_limit = active_runtime_speed_limit_bps;
        for (const auto& [key, value] : request.headers) {
            if (key == "X-NDM-Download-Id") { std::from_chars(value.data(), value.data() + value.size(), download_id); continue; }
            if (key == "X-NDM-Speed-Limit") { std::from_chars(value.data(), value.data() + value.size(), speed_limit); continue; }
            headers << key << ": " << value << '\n';
        }
        if (!request.get_body) headers << "X-NDM-Request-Method: HEAD\n";
        int64_t range_start = -1, range_end = -1;
        const auto range = request.headers.find("Range");
        if (range != request.headers.end()) {
            const auto equal = range->second.find('=');
            const auto dash = range->second.find('-', equal == std::string::npos ? 0 : equal + 1);
            if (equal != std::string::npos && dash != std::string::npos) {
                std::from_chars(range->second.data() + equal + 1, range->second.data() + dash, range_start);
                if (dash + 1 < range->second.size()) std::from_chars(range->second.data() + dash + 1, range->second.data() + range->second.size(), range_end);
            }
        }
        int32_t status = 0;
        int64_t written = 0;
        const int32_t result = ndm_http_get_to_file(download_id >= 0 ? download_id : static_cast<int64_t>(sequence),
            request.url.c_str(), headers.str().c_str(), path.c_str(), range_start, range_end, speed_limit, 0, &status, &written);
        if (result != 0) throw std::runtime_error("native HTTP transport failed: " + std::to_string(result));
        struct Body {
            explicit Body(std::filesystem::path value) : path(std::move(value)), stream(path, std::ios::binary) {}
            std::filesystem::path path;
            std::ifstream stream;
            std::mutex mutex;
        };
        auto body = std::make_shared<Body>(path);
        if (!body->stream) { std::filesystem::remove(path, ec); throw std::runtime_error("cannot open HTTP response body"); }
        HttpResponseInfo info;
        info.status_code = status;
        info.request_url = request.url;
        info.content_length = written;
        info.partial = status == 206;
        info.total_length = written;
        info.request_headers = request.headers;
        if (!request.get_body) {
            std::filesystem::remove(path, ec);
            return {std::move(info), {}, written};
        }
        HttpSource source;
        source.read = [body](uint8_t* target, size_t size) {
            std::lock_guard<std::mutex> lock(body->mutex);
            body->stream.read(reinterpret_cast<char*>(target), static_cast<std::streamsize>(size));
            const auto count = body->stream.gcount();
            return count > 0 ? static_cast<int64_t>(count) : -1;
        };
        source.close = [body] {
            std::lock_guard<std::mutex> lock(body->mutex);
            body->stream.close();
            std::error_code remove_error;
            std::filesystem::remove(body->path, remove_error);
        };
        return {std::move(info), std::move(source), written};
    }
private:
    std::filesystem::path staging_dir_;
};

struct Runtime {
    explicit Runtime(std::filesystem::path directory)
        : storage(std::move(directory)), client(std::make_shared<RuntimeHttpClient>(storage / ".http")), registry() {
        std::filesystem::create_directories(items_dir(), fs_error);
        if (fs_error) throw std::runtime_error("cannot create native manager storage directory");
        registry.add(std::make_shared<CallbackDownloader>("http",
            [](const IDownloadItem& item) { return dynamic_cast<const HttpDownloadItem*>(&item) != nullptr; },
            [this](std::shared_ptr<IDownloadItem> base) {
                auto item = std::dynamic_pointer_cast<HttpDownloadItem>(base);
                auto dest = std::make_shared<SimpleDownloadDestination>(output_path(*item).string(), item->id, true);
                return std::make_shared<HttpDownloadJob>(item, client, dest, [this](const HttpDownloadItem& value) { save(value); });
            }));
        registry.add(std::make_shared<CallbackDownloader>("hls",
            [](const IDownloadItem& item) { return dynamic_cast<const HLSDownloadItem*>(&item) != nullptr; },
            [this](std::shared_ptr<IDownloadItem> base) {
                auto item = std::dynamic_pointer_cast<HLSDownloadItem>(base);
                const auto output = output_path(*item);
                auto dest = std::make_shared<SegmentedDownloadDestination>(output.string(), (storage / ".parts" / std::to_string(item->id)).string());
                auto job = std::make_shared<HLSDownloadJob>(item, client, dest,
                    [this](const HLSDownloadItem& value, const std::vector<MediaSegment>& parts) {
                        save(value);
                        save_hls_checkpoint(value.id, parts);
                    });
                job->restore_completed_segments(load_hls_checkpoint(item->id));
                return job;
            }));
        manager = std::make_unique<DownloadManager>(registry,
            [this] { return load_items(); },
            [this](const IDownloadItem& item) { save(item); },
            [this](int64_t id) { remove_record(id); });
        listener = manager->subscribe([this](const DownloadManagerEvent& event) { on_event(event); });
        manager->boot();
        queues = std::make_unique<QueueManager>(
            [this](int64_t id) { (void)start_worker(id); },
            [this](int64_t id) { if (manager) (void)manager->pause(id); ndm_http_cancel(id); },
            [](const QueueEvent& event) {
                if (event.type == QueueEventType::BecameEmpty) ndm_dispatch_completion_event(2, event.queue_id);
                else if (event.type == QueueEventType::EndTimeReached && event.was_active)
                    ndm_dispatch_completion_event(3, event.queue_id);
            });
        queues->boot();
        main_queue = queues->main_queue();
        if (main_queue) { main_queue->set_max_concurrent(2); main_queue->start(); }
        scheduler_thread = std::thread([this] {
            std::unique_lock<std::mutex> lock(schedule_mutex);
            while (!stopping.load()) {
                if (schedule_cv.wait_for(lock, std::chrono::seconds(1), [this] { return stopping.load(); })) break;
                auto queue = main_queue;
                lock.unlock();
                if (queue) queue->check_schedule(std::chrono::duration_cast<std::chrono::milliseconds>(
                    std::chrono::system_clock::now().time_since_epoch()).count());
                lock.lock();
            }
        });
        ndm_http_set_progress_callback(&Runtime::http_progress, this);
    }
    ~Runtime() {
        shutdown();
        if (manager && listener) manager->unsubscribe(listener);
    }
    void shutdown() {
        bool expected = false;
        if (!stopping.compare_exchange_strong(expected, true)) return;
        schedule_cv.notify_all();
        if (scheduler_thread.joinable()) scheduler_thread.join();
        if (main_queue) main_queue->stop();
        ndm_http_set_progress_callback(nullptr, nullptr);
        std::vector<int64_t> ids;
        {
            std::lock_guard<std::mutex> lock(workers_mutex);
            ids.assign(running.begin(), running.end());
        }
        for (const auto id : ids) {
            ndm_http_cancel(id);
            if (manager) (void)manager->pause(id);
        }
        for (auto& thread : workers) if (thread.joinable()) thread.join();
        std::lock_guard<std::mutex> lock(workers_mutex);
        running.clear();
        workers.clear();
    }
    std::filesystem::path items_dir() const { return storage / "items"; }
    std::filesystem::path record_path(int64_t id) const { return items_dir() / (std::to_string(id) + ".json"); }
    std::filesystem::path output_path(const IDownloadItem& item) const { return std::filesystem::path(item.folder) / item.name; }
    void save(const IDownloadItem& item) {
        const auto encoded = encode_item(item);
        const auto path = record_path(item.id).string();
        if (ndm_atomic_write_file(path.c_str(), reinterpret_cast<const uint8_t*>(encoded.data()), encoded.size()) != 0)
            throw std::runtime_error("could not persist native download record");
    }
    void remove_record(int64_t id) {
        std::error_code ec;
        std::filesystem::remove(record_path(id), ec);
        std::filesystem::remove(hls_checkpoint_path(id), ec);
    }
    std::filesystem::path hls_checkpoint_path(int64_t id) const {
        return storage / "hls_checkpoints" / (std::to_string(id) + ".checkpoint");
    }
    std::map<int64_t, std::string> load_hls_checkpoint(int64_t id) const {
        std::ifstream file(hls_checkpoint_path(id), std::ios::binary);
        std::map<int64_t, std::string> result;
        std::string id_line, url;
        while (std::getline(file, id_line) && std::getline(file, url)) {
            int64_t segment = -1;
            const auto parsed = std::from_chars(id_line.data(), id_line.data() + id_line.size(), segment);
            if (parsed.ec == std::errc{} && segment >= 0 && !url.empty()) result[segment] = std::move(url);
        }
        return result;
    }
    void save_hls_checkpoint(int64_t id, const std::vector<MediaSegment>& parts) {
        std::error_code ec;
        const auto path = hls_checkpoint_path(id);
        std::filesystem::create_directories(path.parent_path(), ec);
        if (ec) throw std::runtime_error("cannot create HLS checkpoint directory");
        std::ostringstream out;
        for (const auto& part : parts) {
            if (!part.completed) continue;
            out << part.segment_index << '\n' << part.link << '\n';
        }
        const auto encoded = out.str();
        if (ndm_atomic_write_file(path.c_str(), reinterpret_cast<const uint8_t*>(encoded.data()), encoded.size()) != 0)
            throw std::runtime_error("could not persist HLS segment checkpoint");
    }
    std::vector<std::shared_ptr<IDownloadItem>> load_items() {
        std::vector<std::shared_ptr<IDownloadItem>> out;
        std::error_code ec;
        for (std::filesystem::directory_iterator it(items_dir(), ec), end; !ec && it != end; it.increment(ec)) {
            if (!it->is_regular_file() || it->path().extension() != ".json") continue;
            std::ifstream file(it->path(), std::ios::binary);
            std::ostringstream text;
            text << file.rdbuf();
            try {
                auto item = decode_item(text.str());
                if (item->id >= 0 && !item->url.empty()) out.push_back(std::move(item));
            } catch (...) {}
        }
        return out;
    }
    void emit(int32_t kind, const std::shared_ptr<IDownloadItem>& item, int64_t downloaded = 0, const std::string& error = {}) {
        ndm_manager_event_callback callback = nullptr;
        void* user = nullptr;
        { std::lock_guard<std::mutex> lock(callback_mutex); callback = manager_callback; user = manager_callback_user; }
        if (!callback || !item) return;
        callback(kind, item->id, static_cast<int32_t>(item->status), downloaded,
            item->content_length, error.empty() ? 0 : 1, user);
    }
    void on_event(const DownloadManagerEvent& event) {
        if (!event.item) return;
        switch (event.type) {
        case DownloadManagerEventType::JobAdded: emit(0, event.item); break;
        case DownloadManagerEventType::JobStarted: emit(1, event.item); break;
        case DownloadManagerEventType::JobPaused: emit(2, event.item, 0, event.error); break;
        case DownloadManagerEventType::JobResumed: emit(3, event.item); break;
        case DownloadManagerEventType::JobCompleted: emit(5, event.item, event.item->content_length); break;
        case DownloadManagerEventType::JobFailed: emit(6, event.item, 0, event.error); break;
        case DownloadManagerEventType::JobRemoved: emit(7, event.item); break;
        default: break;
        }
        if (main_queue && (event.type == DownloadManagerEventType::JobCompleted ||
            event.type == DownloadManagerEventType::JobFailed)) main_queue->on_finished(event.item->id);
    }
    static void http_progress(int64_t id, int64_t received, int64_t total, void* user_data) {
        auto* self = static_cast<Runtime*>(user_data);
        if (!self) return;
        const auto target = self->manager->job(id);
        if (!target) return;
        const auto item = target->item();
        const auto base = dynamic_cast<HLSDownloadItem*>(item.get()) ? std::max<int64_t>(0, target->downloaded_size()) : 0;
        const auto downloaded = base + received;
        const auto content_length = dynamic_cast<HLSDownloadItem*>(item.get())
            ? item->content_length : (total > 0 ? total : item->content_length);
        ndm_manager_event_callback callback = nullptr;
        void* user = nullptr;
        { std::lock_guard<std::mutex> lock(callback_mutex); callback = manager_callback; user = manager_callback_user; }
        if (callback) callback(4, item->id, static_cast<int32_t>(item->status), downloaded,
            content_length, 0, user);
    }
    void run(int64_t id) {
        active_runtime_download_id = id;
        active_runtime_speed_limit_bps = manager->job(id)->item()->speed_limit;
        manager->resume(id);
        active_runtime_download_id = -1;
        active_runtime_speed_limit_bps = 0;
        std::lock_guard<std::mutex> lock(workers_mutex);
        running.erase(id);
    }
    bool start_worker(int64_t id) {
        if (stopping.load()) return false;
        const auto job = manager->job(id);
        if (!job || job->item()->status == DownloadStatus::Completed) return false;
        std::lock_guard<std::mutex> lock(workers_mutex);
        if (stopping.load()) return false;
        if (running.contains(id)) return false;
        running.insert(id);
        workers.emplace_back([this, id] { run(id); });
        return true;
    }
    bool start(int64_t id) {
        if (stopping.load() || !manager || !manager->job(id) || !main_queue) return false;
        return main_queue->add(id);
    }
    void configure_queue(int32_t max_concurrent, bool start_enabled, bool end_enabled,
        int32_t days_mask, int32_t start_hour, int32_t start_minute, int32_t end_hour, int32_t end_minute) {
        if (!main_queue) return;
        main_queue->set_max_concurrent(max_concurrent);
        main_queue->configure_schedule(start_enabled, end_enabled, days_mask,
            start_hour, start_minute, end_hour, end_minute);
    }
    bool set_queue_running(bool running_state) {
        if (!main_queue) return false;
        if (running_state) main_queue->start(); else main_queue->stop();
        return true;
    }
    bool pause_item(int64_t id) {
        if (!manager) return false;
        if (main_queue && main_queue->remove(id)) { ndm_http_cancel(id); return true; }
        const bool paused = manager->pause(id);
        ndm_http_cancel(id);
        return paused;
    }
    bool recover() {
        manager->boot();
        for (const auto& item : manager->download_list()) {
            if (item->status != DownloadStatus::Completed && item->status != DownloadStatus::Error)
                (void)start(item->id);
        }
        return true;
    }

    std::filesystem::path storage;
    std::error_code fs_error;
    std::shared_ptr<RuntimeHttpClient> client;
    DownloaderRegistry registry;
    std::unique_ptr<DownloadManager> manager;
    std::unique_ptr<QueueManager> queues;
    std::shared_ptr<DownloadQueue> main_queue;
    uint64_t listener = 0;
    std::atomic_bool stopping{false};
    std::mutex workers_mutex;
    std::set<int64_t> running;
    std::vector<std::thread> workers;
    std::mutex schedule_mutex;
    std::condition_variable schedule_cv;
    std::thread scheduler_thread;
};

std::mutex runtime_mutex;
std::shared_ptr<Runtime> runtime_instance;
std::shared_ptr<Runtime> runtime() { std::lock_guard<std::mutex> lock(runtime_mutex); return runtime_instance; }
int64_t add_item(std::shared_ptr<IDownloadItem> item) {
    auto instance = runtime();
    if (!instance || !item) return -1;
    try { NewDownloadItemProps props; props.item = std::move(item); return instance->manager->add_download(std::move(props)); }
    catch (...) { return -1; }
}
} // namespace
} // namespace ndm

extern "C" {
NDM_API void ndm_manager_set_event_callback(ndm_manager_event_callback callback, void* user_data) {
    std::lock_guard<std::mutex> lock(ndm::callback_mutex);
    ndm::manager_callback = callback;
    ndm::manager_callback_user = user_data;
}
NDM_API int32_t ndm_manager_init(const char* storage_dir) {
    if (!storage_dir || !*storage_dir) return -1;
    try {
        std::lock_guard<std::mutex> lock(ndm::runtime_mutex);
        if (ndm::runtime_instance) return ndm::runtime_instance->storage == std::filesystem::path(storage_dir) ? 0 : -3;
        ndm::runtime_instance = std::make_shared<ndm::Runtime>(storage_dir);
        return 0;
    } catch (...) { return -2; }
}
NDM_API int32_t ndm_manager_recover(void) {
    auto instance = ndm::runtime();
    if (!instance) return -1;
    try { return instance->recover() ? 0 : -2; } catch (...) { return -3; }
}
NDM_API int32_t ndm_manager_has_recoverable_records(const char* storage_dir) {
    if (!storage_dir || !*storage_dir) return -1;
    std::error_code ec;
    const auto items_dir = std::filesystem::path(storage_dir) / "items";
    if (!std::filesystem::is_directory(items_dir, ec) || ec) return 0;
    for (std::filesystem::directory_iterator it(items_dir, ec), end; !ec && it != end; it.increment(ec)) {
        if (!it->is_regular_file() || it->path().extension() != ".json") continue;
        std::ifstream file(it->path(), std::ios::binary);
        std::ostringstream text;
        text << file.rdbuf();
        try {
            const auto item = ndm::decode_item(text.str());
            if (item->id >= 0 && !item->url.empty() && item->status != ndm::DownloadStatus::Completed &&
                item->status != ndm::DownloadStatus::Error) return 1;
        } catch (...) {}
    }
    return 0;
}
NDM_API void ndm_manager_shutdown(void) {
    std::shared_ptr<ndm::Runtime> instance;
    {
        std::lock_guard<std::mutex> lock(ndm::runtime_mutex);
        instance = std::move(ndm::runtime_instance);
    }
    {
        std::lock_guard<std::mutex> lock(ndm::callback_mutex);
        ndm::manager_callback = nullptr;
        ndm::manager_callback_user = nullptr;
    }
    if (instance) instance->shutdown();
}
NDM_API int64_t ndm_manager_add_http(const char* url, const char* page, const char* folder, const char* name,
    const char* headers_lines, const char* username, const char* password, const char* user_agent,
    int32_t thread_count, int64_t speed_limit_bps, int32_t retry_count, const char* per_host_settings) {
    if (!url || !folder || !name) return -1;
    try {
        auto item = std::make_shared<ndm::HttpDownloadItem>();
        item->url = url; item->page = page ? page : ""; item->folder = folder; item->name = ndm::safe_filename(name);
        item->request_headers = ndm::parse_headers(headers_lines);
        if (username && *username) item->user = username;
        if (password && *password) item->pass = password;
        if (user_agent && *user_agent) item->agent = user_agent;
        if (thread_count > 0) item->preferred_connection_count = std::clamp(thread_count, 1, 32);
        item->speed_limit = std::max<int64_t>(0, speed_limit_bps);
        item->retry_count = std::clamp(retry_count, 0, 100);
        item->per_host_settings = per_host_settings ? per_host_settings : "";
        ndm::apply_host_settings(*item);
        return ndm::add_item(std::move(item));
    } catch (...) { return -1; }
}
NDM_API int64_t ndm_manager_add_hls(const char* url, const char* page, const char* folder, const char* name,
    const char* headers_lines, const char* username, const char* password, const char* user_agent, int32_t remux_to_mp4) {
    if (!url || !folder || !name) return -1;
    try {
        auto item = std::make_shared<ndm::HLSDownloadItem>();
        item->url = url; item->page = page ? page : ""; item->folder = folder; item->name = ndm::safe_filename(name);
        item->request_headers = ndm::parse_headers(headers_lines);
        if (username && *username) item->user = username;
        if (password && *password) item->pass = password;
        if (user_agent && *user_agent) item->agent = user_agent;
        item->remux_to_mp4 = remux_to_mp4 != 0;
        return ndm::add_item(std::move(item));
    } catch (...) { return -1; }
}
NDM_API int32_t ndm_manager_start(int64_t id) { try { auto r = ndm::runtime(); return r && r->start(id) ? 1 : 0; } catch (...) { return 0; } }
NDM_API int32_t ndm_manager_resume(int64_t id) { return ndm_manager_start(id); }
NDM_API int32_t ndm_manager_queue_set_running(int32_t running) {
    try { auto instance = ndm::runtime(); return instance && instance->set_queue_running(running != 0) ? 1 : 0; }
    catch (...) { return 0; }
}
NDM_API int32_t ndm_manager_queue_configure(int32_t max_concurrent, int32_t start_enabled,
    int32_t end_enabled, int32_t days_mask, int32_t start_hour, int32_t start_minute,
    int32_t end_hour, int32_t end_minute) {
    try {
        auto instance = ndm::runtime();
        if (!instance) return 0;
        instance->configure_queue(max_concurrent, start_enabled != 0, end_enabled != 0,
            days_mask, start_hour, start_minute, end_hour, end_minute);
        return 1;
    } catch (...) { return 0; }
}
NDM_API int32_t ndm_manager_pause(int64_t id) {
    try { auto r = ndm::runtime(); return r && r->pause_item(id) ? 1 : 0; } catch (...) { return 0; }
}
NDM_API int32_t ndm_manager_cancel(int64_t id) { return ndm_manager_remove(id, 1); }
NDM_API int32_t ndm_manager_remove(int64_t id, int32_t remove_output) {
    try {
        auto r = ndm::runtime(); if (!r) return 0;
        (void)r->pause_item(id);
        return r->manager->delete_download(id, remove_output != 0) ? 1 : 0;
    } catch (...) { return 0; }
}
NDM_API int64_t ndm_manager_get_items_json(char* out_json, size_t capacity) {
    try {
        auto r = ndm::runtime(); if (!r) return -1;
        std::string json = "["; bool first = true;
        for (const auto& item : r->manager->download_list()) {
            if (!first) json += ',';
            first = false;
            auto record = ndm::encode_item(*item);
            if (!record.empty() && record.back() == '}') record.pop_back();
            const auto job = r->manager->job(item->id);
            const auto downloaded = job ? job->downloaded_size() : (item->status == ndm::DownloadStatus::Completed ? item->content_length : 0);
            const auto job_status = job ? job->status() : ndm::DownloadJobStatus{};
            record += ",\"downloaded\":" + std::to_string(std::max<int64_t>(0, downloaded)) +
                ",\"job_phase\":" + std::to_string(static_cast<int32_t>(job_status.phase)) +
                ",\"error\":\"" + ndm::json_escape(job_status.error) + "\"}";
            json += record;
        }
        json += ']';
        const auto required = static_cast<int64_t>(json.size() + 1);
        if (!out_json || capacity == 0) return required;
        if (capacity < static_cast<size_t>(required)) return -2;
        std::copy(json.begin(), json.end(), out_json); out_json[json.size()] = '\0';
        return required;
    } catch (...) { return -3; }
}
}

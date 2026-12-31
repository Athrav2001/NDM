#include "neo/storage.hpp"

#include "neo/filename_util.hpp"
#include "neo/json.hpp"
#include <filesystem>
#include <fstream>
#include <sstream>

namespace fs = std::filesystem;

namespace neo {

bool atomic_write_file(const std::string& path, const std::string& content) {
    std::error_code ec;
    fs::path p(path);
    if (p.has_parent_path()) {
        fs::create_directories(p.parent_path(), ec);
    }
    std::string tmp_path = path + ".tmp";
    {
        std::ofstream out(tmp_path, std::ios::binary | std::ios::trunc);
        if (!out.is_open()) return false;
        out.write(content.data(), static_cast<std::streamsize>(content.size()));
        out.flush();
        if (!out.good()) return false;
    }
    fs::rename(tmp_path, path, ec);
    if (ec) {
        fs::remove(tmp_path, ec);
        return false;
    }
    return true;
}

bool read_entire_file(const std::string& path, std::string& out_content) {
    std::ifstream in(path, std::ios::binary);
    if (!in.is_open()) return false;
    std::ostringstream oss;
    oss << in.rdbuf();
    out_content = oss.str();
    return true;
}

DownloadStorage::DownloadStorage(std::string base_dir)
    : base_dir_(std::move(base_dir)) {
    std::error_code ec;
    fs::create_directories(base_dir_, ec);
    fs::create_directories(join_path(base_dir_, "parts"), ec);
}

std::string DownloadStorage::downloads_path() const {
    return join_path(base_dir_, "downloads.json");
}

std::string DownloadStorage::parts_path(int64_t download_id) const {
    return join_path(join_path(base_dir_, "parts"), std::to_string(download_id) + ".json");
}

std::string DownloadStorage::queues_path() const {
    return join_path(base_dir_, "queues.json");
}

std::string DownloadStorage::meta_path() const {
    return join_path(base_dir_, "meta.json");
}

bool DownloadStorage::save_downloads(const std::vector<DownloadItem>& items) {
    std::lock_guard<std::mutex> lock(mutex_);
    JsonValue::Array arr;
    arr.reserve(items.size());

    for (const auto& item : items) {
        JsonValue::Object obj;
        obj["id"] = item.id;
        obj["url"] = item.url;
        obj["folder"] = item.folder;
        obj["name"] = item.name;
        obj["kind"] = kind_to_string(item.kind);
        obj["status"] = status_to_string(item.status);
        obj["content_length"] = item.content_length;
        obj["downloaded_bytes"] = item.downloaded_bytes;
        obj["supports_resume"] = item.supports_resume;
        obj["etag"] = item.etag;
        obj["last_modified"] = item.last_modified;
        obj["content_type"] = item.content_type;
        obj["error_message"] = item.error_message;
        obj["queue_name"] = item.queue_name;
        obj["thread_count"] = item.thread_count;
        obj["speed_limit_bps"] = item.speed_limit_bytes_per_sec;
        obj["created_at_ms"] = item.created_at_ms;
        obj["updated_at_ms"] = item.updated_at_ms;

        JsonValue::Object hdrs;
        for (const auto& [k, v] : item.headers) hdrs[k] = v;
        obj["headers"] = JsonValue(std::move(hdrs));

        arr.emplace_back(std::move(obj));
    }

    return atomic_write_file(downloads_path(), JsonValue(std::move(arr)).dump(true));
}

std::vector<DownloadItem> DownloadStorage::load_downloads() {
    std::lock_guard<std::mutex> lock(mutex_);
    std::string text;
    if (!read_entire_file(downloads_path(), text)) return {};
    auto parsed = JsonValue::parse(text);
    if (!parsed || !parsed->is_array()) return {};

    std::vector<DownloadItem> result;
    for (const auto& val : parsed->as_array()) {
        if (!val.is_object()) continue;
        DownloadItem item;
        item.id = val.get_int("id", 0);
        item.url = val.get_string("url");
        item.folder = val.get_string("folder");
        item.name = val.get_string("name");
        item.kind = kind_from_string(val.get_string("kind", "http"));
        item.status = status_from_string(val.get_string("status", "added"));
        item.content_length = val.get_int("content_length", -1);
        item.downloaded_bytes = val.get_int("downloaded_bytes", 0);
        item.supports_resume = val.get_bool("supports_resume", false);
        item.etag = val.get_string("etag");
        item.last_modified = val.get_string("last_modified");
        item.content_type = val.get_string("content_type");
        item.error_message = val.get_string("error_message");
        item.queue_name = val.get_string("queue_name", "default");
        item.thread_count = static_cast<int>(val.get_int("thread_count", 4));
        item.speed_limit_bytes_per_sec = val.get_int("speed_limit_bps", 0);
        item.created_at_ms = val.get_int("created_at_ms", 0);
        item.updated_at_ms = val.get_int("updated_at_ms", 0);

        if (const auto* hdrs = val.get("headers"); hdrs && hdrs->is_object()) {
            for (const auto& [k, v] : hdrs->as_object()) {
                if (v.is_string()) item.headers[k] = v.as_string();
            }
        }
        result.push_back(std::move(item));
    }
    return result;
}

bool DownloadStorage::save_parts(int64_t download_id, const std::vector<PartState>& parts) {
    std::lock_guard<std::mutex> lock(mutex_);
    JsonValue::Array arr;
    arr.reserve(parts.size());
    for (const auto& p : parts) {
        JsonValue::Object obj;
        obj["id"] = p.id;
        obj["from"] = p.from;
        obj["to"] = p.to;
        obj["current"] = p.current;
        obj["finished"] = p.finished;
        obj["error_count"] = p.error_count;
        obj["status"] = p.status;
        arr.emplace_back(std::move(obj));
    }
    return atomic_write_file(parts_path(download_id), JsonValue(std::move(arr)).dump(true));
}

std::vector<PartState> DownloadStorage::load_parts(int64_t download_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    std::string text;
    if (!read_entire_file(parts_path(download_id), text)) return {};
    auto parsed = JsonValue::parse(text);
    if (!parsed || !parsed->is_array()) return {};

    std::vector<PartState> parts;
    for (const auto& val : parsed->as_array()) {
        if (!val.is_object()) continue;
        PartState p;
        p.id = static_cast<int>(val.get_int("id", 0));
        p.from = val.get_int("from", 0);
        p.to = val.get_int("to", -1);
        p.current = val.get_int("current", 0);
        p.finished = val.get_bool("finished", false);
        p.error_count = static_cast<int>(val.get_int("error_count", 0));
        p.status = val.get_string("status", "idle");
        parts.push_back(std::move(p));
    }
    return parts;
}

bool DownloadStorage::remove_parts(int64_t download_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    std::error_code ec;
    return fs::remove(parts_path(download_id), ec);
}

bool DownloadStorage::save_queues(const std::vector<std::string>& queue_names) {
    std::lock_guard<std::mutex> lock(mutex_);
    JsonValue::Array arr;
    for (const auto& q : queue_names) arr.emplace_back(q);
    return atomic_write_file(queues_path(), JsonValue(std::move(arr)).dump(true));
}

std::vector<std::string> DownloadStorage::load_queues() {
    std::lock_guard<std::mutex> lock(mutex_);
    std::string text;
    if (!read_entire_file(queues_path(), text)) return {"default"};
    auto parsed = JsonValue::parse(text);
    if (!parsed || !parsed->is_array()) return {"default"};
    std::vector<std::string> names;
    for (const auto& v : parsed->as_array()) {
        if (v.is_string() && !v.as_string().empty()) names.push_back(v.as_string());
    }
    if (names.empty()) names.push_back("default");
    return names;
}

bool DownloadStorage::save_next_id(int64_t next_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    JsonValue::Object obj;
    obj["next_id"] = next_id;
    return atomic_write_file(meta_path(), JsonValue(std::move(obj)).dump(true));
}

int64_t DownloadStorage::load_next_id() {
    std::lock_guard<std::mutex> lock(mutex_);
    std::string text;
    if (!read_entire_file(meta_path(), text)) return 1;
    auto parsed = JsonValue::parse(text);
    if (!parsed || !parsed->is_object()) return 1;
    int64_t v = parsed->get_int("next_id", 1);
    return v < 1 ? 1 : v;
}

} // namespace neo

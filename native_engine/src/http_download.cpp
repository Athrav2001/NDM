#include "ndm_http_download.hpp"
#include "ndm_part_downloader.hpp"
#include "ndm_engine.h"

#include <array>
#include <atomic>
#include <chrono>
#include <fstream>
#include <stdexcept>
#include <thread>
#include <vector>

namespace ndm {
namespace {
int64_t now_ms() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();
}
DownloadJobStatus make_status(DownloadJobPhase phase, int32_t order, DownloadStatus status,
    std::string error = {}) {
    DownloadJobStatus result;
    result.phase = phase;
    result.order = order;
    result.download_status = status;
    result.error = std::move(error);
    return result;
}
}

HttpDownloadCredentials HttpDownloadCredentials::from(const IHttpDownloadCredentials& value) {
    HttpDownloadCredentials result;
    result.url = value.link();
    result.page = value.download_page();
    result.request_headers = value.headers();
    result.user = value.username();
    result.pass = value.password();
    result.agent = value.user_agent();
    result.paired_audio = value.paired_audio_link();
    result.audio_ext = value.paired_audio_ext();
    result.format_id = value.yt_dlp_format_id();
    result.used_cookies = value.yt_dlp_used_cookies();
    return result;
}
void HttpDownloadItem::apply_credentials(const IHttpDownloadCredentials& credentials) {
    url = credentials.link();
    page = credentials.download_page();
    request_headers = credentials.headers();
    user = credentials.username();
    pass = credentials.password();
    agent = credentials.user_agent();
    paired_audio = credentials.paired_audio_link();
    audio_ext = credentials.paired_audio_ext();
    format_id = credentials.yt_dlp_format_id();
    used_cookies = credentials.yt_dlp_used_cookies();
}
HttpDownloadItem HttpDownloadItem::create_with_credentials(const HttpDownloadCredentials& credentials,
    int64_t item_id, std::string item_folder, std::string item_name) {
    credentials.validate_credentials();
    HttpDownloadItem item;
    item.apply_credentials(credentials);
    item.id = item_id;
    item.folder = std::move(item_folder);
    item.name = std::move(item_name);
    item.validate_item();
    return item;
}

std::mutex YtDlpFallbackBridge::mutex_;
std::shared_ptr<YtDlpFallbackHandler> YtDlpFallbackBridge::handler_;
void YtDlpFallbackBridge::set_handler(std::shared_ptr<YtDlpFallbackHandler> handler) {
    std::lock_guard<std::mutex> lock(mutex_);
    handler_ = std::move(handler);
}
std::shared_ptr<YtDlpFallbackHandler> YtDlpFallbackBridge::handler() {
    std::lock_guard<std::mutex> lock(mutex_);
    return handler_;
}

HttpDownloadJob::HttpDownloadJob(std::shared_ptr<HttpDownloadItem> item, std::shared_ptr<HttpDownloaderClient> client,
    std::shared_ptr<DownloadDestination> destination, SaveState save)
    : DownloadJob(item), http_item_(std::move(item)), client_(std::move(client)),
      destination_(std::move(destination)), save_(std::move(save)) {
    if (!client_ || !destination_) throw std::invalid_argument("HTTP download job needs a client and destination");
}
void HttpDownloadJob::actual_boot() {
    http_item_->validate_item();
    if (http_item_->content_length > 0 && !destination_->parts_valid(http_item_->content_length))
        http_item_->content_length = IDownloadItem::length_unknown;
}
void HttpDownloadJob::initialize_destination() {
    if (!destination_) throw std::logic_error("HTTP destination is not initialized");
}
void HttpDownloadJob::reset() {
    cancel_.store(true);
    destination_->cleanup();
    http_item_->content_length = IDownloadItem::length_unknown;
    http_item_->server_etag.reset();
    http_item_->status = DownloadStatus::Added;
    http_item_->start_time.reset();
    http_item_->complete_time.reset();
    http_item_->use_yt_dlp_fallback = false;
    set_status(make_status(DownloadJobPhase::Idle, 2, DownloadStatus::Added));
    save_state();
}
void HttpDownloadJob::resume() {
    ensure_booted();
    if (is_active()) return;
    cancel_.store(false);
    set_status(make_status(DownloadJobPhase::Resuming, 0, DownloadStatus::Downloading));
    http_item_->status = DownloadStatus::Downloading;
    if (!http_item_->start_time) http_item_->start_time = now_ms();
    try {
        HttpCredentials credentials;
        credentials.link = http_item_->url;
        credentials.headers = http_item_->request_headers;
        credentials.username = http_item_->user;
        credentials.password = http_item_->pass;
        credentials.user_agent = http_item_->agent;
        credentials.download_id = http_item_->id;
        credentials.speed_limit_bps = http_item_->speed_limit;
        const auto metadata = client_->head(credentials);
        const int64_t total_length = metadata.is_successful() ? metadata.total_length : IDownloadItem::length_unknown;
        if (total_length > 0) {
            ranged_mode_.store(true);
            http_item_->content_length = total_length;
            const auto* simple = dynamic_cast<SimpleDownloadDestination*>(destination_.get());
            if (!simple) throw std::runtime_error("HTTP destination does not support ranged parts");
            const auto state_path = std::filesystem::path(destination_->output_path() + ".ndm_parts");
            std::vector<RangedPart> parts;
            bool restored = false;
            {
                std::ifstream state(state_path, std::ios::binary);
                int64_t saved_total = -1;
                if (state >> saved_total && saved_total == total_length) {
                    int64_t from = 0, to = -1, current = 0;
                    while (state >> from >> to >> current) {
                        if (from < 0 || to < from || to >= total_length || current < from || current > to + 1) { parts.clear(); break; }
                        RangedPart part;
                        part.from = from; part.to = to; part.bounded = true; part.current = current;
                        parts.push_back(part);
                    }
                    restored = !parts.empty() && parts.front().from == 0 && parts.back().to == total_length - 1;
                    for (size_t i = 1; restored && i < parts.size(); ++i) restored = parts[i - 1].to + 1 == parts[i].from;
                }
            }
            if (!restored) {
                parts.clear();
                const int64_t prefix = 0;
                const int32_t requested = std::clamp(http_item_->preferred_connection_count.value_or(1), 1, 32);
                const int64_t remaining = total_length - prefix;
                const int32_t count = static_cast<int32_t>(std::min<int64_t>(requested, std::max<int64_t>(1, remaining / (1024 * 1024))));
                const int64_t part_size = (remaining + count - 1) / count;
                for (int32_t i = 0; i < count; ++i) {
                    RangedPart part;
                    part.from = prefix + static_cast<int64_t>(i) * part_size;
                    part.to = std::min<int64_t>(total_length - 1, part.from + part_size - 1);
                    part.current = part.from;
                    part.bounded = part.from <= part.to;
                    if (part.bounded) parts.push_back(part);
                }
            }
            if (parts.empty()) throw std::runtime_error("could not restore or create HTTP ranges");
            if (!restored) {
                if (!destination_->prepare_file(total_length)) throw std::runtime_error("could not prepare destination file");
                auto truncate = destination_->get_writer(INT64_MIN, 0, false);
                if (!truncate) throw std::runtime_error("could not initialize ranged destination");
                destination_->on_part_completed(INT64_MIN);
            }
            if (!destination_->prepare_file(total_length)) throw std::runtime_error("could not allocate ranged destination");

            std::vector<std::shared_ptr<std::atomic<int64_t>>> offsets;
            offsets.reserve(parts.size());
            int64_t initial_downloaded = 0;
            for (const auto& part : parts) {
                offsets.push_back(std::make_shared<std::atomic<int64_t>>(part.current));
                initial_downloaded += part.current - part.from;
            }
            ranged_downloaded_.store(initial_downloaded);
            std::mutex state_mutex;
            const auto persist_parts = [&] {
                std::lock_guard<std::mutex> lock(state_mutex);
                std::ofstream state(state_path, std::ios::binary | std::ios::trunc);
                if (!state) throw std::runtime_error("cannot persist HTTP ranged checkpoint");
                state << total_length << '\n';
                for (size_t i = 0; i < parts.size(); ++i)
                    state << parts[i].from << ' ' << parts[i].to << ' ' << offsets[i]->load() << '\n';
                state.flush();
                if (!state.good()) throw std::runtime_error("cannot flush HTTP ranged checkpoint");
            };
            persist_parts();
            set_status(make_status(DownloadJobPhase::Downloading, 0, DownloadStatus::Downloading));
            std::vector<std::shared_ptr<DestWriter>> writers(parts.size());
            std::vector<std::unique_ptr<HttpPartDownloader>> downloaders;
            downloaders.reserve(parts.size());
            for (size_t i = 0; i < parts.size(); ++i) {
                const auto part_id = static_cast<int64_t>(i);
                auto connect = [this, credentials](int64_t start, int64_t end, bool) {
                    if (cancel_.load()) throw std::runtime_error("download canceled");
                    auto connection = std::make_shared<Connection<>>(client_->connect(credentials, start, end));
                    const auto info = connection->response_info();
                    PartResponse response;
                    response.http_code = info.status_code;
                    response.content_length = connection->content_length();
                    response.has_content_range = info.partial;
                    response.range_start = start;
                    response.read = [connection](uint8_t* output, size_t capacity) { return connection->read(output, capacity); };
                    response.close = [connection] { connection->close(); };
                    return response;
                };
                auto write = [&, i, part_id](const uint8_t* data, size_t size) {
                    if (cancel_.load()) return false;
                    if (!writers[i]) writers[i] = destination_->get_writer(part_id, offsets[i]->load(), true);
                    if (!writers[i] || !writers[i]->write(data, size)) return false;
                    offsets[i]->fetch_add(static_cast<int64_t>(size));
                    ranged_downloaded_.fetch_add(static_cast<int64_t>(size));
                    persist_parts();
                    return true;
                };
                downloaders.push_back(std::make_unique<HttpPartDownloader>(http_item_->url, parts[i], connect,
                    write, true, HttpPartDownloader::ReadLimit{}, std::max(1, http_item_->retry_count + 1)));
            }
            for (auto& downloader : downloaders) downloader->start();
            for (auto& downloader : downloaders) downloader->join();
            for (size_t i = 0; i < parts.size(); ++i) if (writers[i]) destination_->on_part_completed(static_cast<int64_t>(i));
            if (cancel_.load()) throw std::runtime_error("download canceled");
            for (const auto& part : parts) if (!part.is_completed()) throw std::runtime_error("HTTP ranged part failed");
            if (!destination_->assemble({}, {}, [](int32_t) {})) throw std::runtime_error("could not assemble ranged destination");
            std::error_code ec;
            std::filesystem::remove(state_path, ec);
            ranged_downloaded_.store(total_length);
        } else {
            auto connection = client_->connect(credentials);
            const auto response = connection.response_info();
            if (!response.is_successful()) throw std::runtime_error("HTTP response status " + std::to_string(response.status_code));
            if (!destination_->prepare_file(response.total_length)) throw std::runtime_error("could not prepare destination file");
            auto writer = destination_->get_writer(http_item_->id, 0, false);
            if (!writer) throw std::runtime_error("could not open destination writer");
            std::array<uint8_t, 64 * 1024> buffer{};
            while (!cancel_.load()) {
                const int64_t count = connection.read(buffer.data(), buffer.size());
                if (count < 0) break;
                if (count == 0) throw std::runtime_error("HTTP source returned no data");
                if (!writer->write(buffer.data(), static_cast<size_t>(count))) throw std::runtime_error("destination write failed");
            }
            connection.close();
            destination_->on_part_completed(http_item_->id);
            if (cancel_.load()) throw std::runtime_error("download canceled");
            http_item_->content_length = response.total_length;
            if (!destination_->assemble({http_item_->id}, {}, [](int32_t) {})) throw std::runtime_error("could not assemble destination");
        }
        http_item_->status = DownloadStatus::Completed;
        http_item_->complete_time = now_ms();
        set_status(make_status(DownloadJobPhase::Finished, 3, DownloadStatus::Completed));
        save_state();
    } catch (const std::exception& error) {
        const auto fallback = YtDlpFallbackBridge::handler();
        if (!cancel_.load() && fallback && !http_item_->use_yt_dlp_fallback &&
            (http_item_->page.has_value() || http_item_->format_id.has_value())) {
            try {
                http_item_->use_yt_dlp_fallback = true;
                const auto process_id = std::string("ndm_native_") + std::to_string(http_item_->id);
                fallback->download_to_file(http_item_->page.value_or(http_item_->url), http_item_->format_id,
                    destination_->output_path(), http_item_->agent, process_id, http_item_->request_headers,
                    http_item_->used_cookies, http_item_->info_json, [this](float percent) {
                        if (percent < 0.0F || percent > 100.0F) return;
                        const auto estimated = http_item_->content_length > 0
                            ? static_cast<int64_t>((static_cast<long double>(http_item_->content_length) * percent) / 100.0L)
                            : downloaded_size();
                        set_status(make_status(DownloadJobPhase::Downloading, 0, DownloadStatus::Downloading));
                        save_state();
                        (void)estimated;
                    });
                std::error_code fallback_error;
                const auto fallback_size = std::filesystem::file_size(destination_->output_path(), fallback_error);
                if (!fallback_error && fallback_size > 0 && fallback_size <= static_cast<uintmax_t>(INT64_MAX)) {
                    http_item_->content_length = static_cast<int64_t>(fallback_size);
                    http_item_->status = DownloadStatus::Completed;
                    http_item_->complete_time = now_ms();
                    set_status(make_status(DownloadJobPhase::Finished, 3, DownloadStatus::Completed));
                    save_state();
                    return;
                }
            } catch (...) { }
        }
        http_item_->status = cancel_.load() ? DownloadStatus::Paused : DownloadStatus::Error;
        set_status(make_status(DownloadJobPhase::Canceled, 2, http_item_->status, error.what()));
        save_state();
    }
}
void HttpDownloadJob::pause(std::string reason) {
    cancel_.store(true);
    destination_->flush();
    http_item_->status = DownloadStatus::Paused;
    set_status(make_status(DownloadJobPhase::Canceled, 2, DownloadStatus::Paused, std::move(reason)));
    save_state();
}
void HttpDownloadJob::save_state() { if (save_) save_(*http_item_); }
int64_t HttpDownloadJob::downloaded_size() const {
    if (ranged_mode_.load()) return ranged_downloaded_.load();
    std::error_code ec;
    const auto* simple = dynamic_cast<const SimpleDownloadDestination*>(destination_.get());
    const auto path = simple ? simple->file_to_write() : destination_->output_path();
    const auto size = std::filesystem::file_size(path, ec);
    return ec || size > static_cast<uintmax_t>(INT64_MAX) ? 0 : static_cast<int64_t>(size);
}
std::shared_ptr<IDownloadItem> HttpDownloadJob::change_config(const std::function<void(IDownloadItem&)>& updater,
    std::shared_ptr<DownloadJobExtraConfig>) {
    if (updater) updater(*http_item_);
    http_item_->validate_item();
    save_state();
    return http_item_;
}
std::shared_ptr<HttpDownloadJob> HttpDownloader::create_job(std::shared_ptr<HttpDownloadItem> item,
    std::shared_ptr<DownloadDestination> destination, HttpDownloadJob::SaveState save) const {
    return std::make_shared<HttpDownloadJob>(std::move(item), client_, std::move(destination), std::move(save));
}

} // namespace ndm

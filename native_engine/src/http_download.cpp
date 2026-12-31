#include "ndm_http_download.hpp"

#include <array>
#include <chrono>
#include <stdexcept>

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
        auto connection = client_->connect(credentials);
        const auto response = connection.response_info();
        if (!response.is_successful()) throw std::runtime_error("HTTP response status " + std::to_string(response.status_code));
        if (response.total_length >= 0) http_item_->content_length = response.total_length;
        if (!destination_->prepare_file(http_item_->content_length)) throw std::runtime_error("could not prepare destination file");
        auto writer = destination_->get_writer(http_item_->id, 0, false);
        if (!writer) throw std::runtime_error("could not open destination writer");
        std::array<uint8_t, 64 * 1024> buffer{};
        set_status(make_status(DownloadJobPhase::Downloading, 0, DownloadStatus::Downloading));
        while (!cancel_.load()) {
            const int64_t count = connection.read(buffer.data(), buffer.size());
            if (count < 0) break;
            if (count == 0) throw std::runtime_error("HTTP source returned no data");
            if (!writer->write(buffer.data(), static_cast<size_t>(count))) throw std::runtime_error("destination write failed");
        }
        connection.close();
        destination_->on_part_completed(http_item_->id);
        if (cancel_.load()) throw std::runtime_error("download canceled");
        if (http_item_->content_length >= 0 && downloaded_size() != http_item_->content_length)
            throw std::runtime_error("downloaded size does not match response length");
        if (!destination_->assemble({http_item_->id}, {}, [](int32_t) {})) throw std::runtime_error("could not assemble destination");
        http_item_->status = DownloadStatus::Completed;
        http_item_->complete_time = now_ms();
        set_status(make_status(DownloadJobPhase::Finished, 3, DownloadStatus::Completed));
        save_state();
    } catch (const std::exception& error) {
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
    std::error_code ec;
    const auto size = std::filesystem::file_size(destination_->output_path(), ec);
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

#pragma once

#include "ndm_download_item.hpp"
#include "ndm_http.hpp"
#include "ndm_parts.hpp"

#include <filesystem>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <string>

namespace ndm {

class IHttpBasedDownloadCredentials : public virtual IDownloadCredentials {
public:
    virtual const std::map<std::string, std::string>& headers() const noexcept = 0;
    virtual const std::optional<std::string>& username() const noexcept = 0;
    virtual const std::optional<std::string>& password() const noexcept = 0;
    virtual const std::optional<std::string>& user_agent() const noexcept = 0;
};

class IHttpDownloadCredentials : public IHttpBasedDownloadCredentials {
public:
    virtual const std::optional<std::string>& paired_audio_link() const noexcept = 0;
    virtual const std::optional<std::string>& paired_audio_ext() const noexcept = 0;
    virtual const std::optional<std::string>& yt_dlp_format_id() const noexcept = 0;
    virtual bool yt_dlp_used_cookies() const noexcept = 0;
};

struct HttpDownloadCredentials final : IHttpDownloadCredentials {
    std::string url;
    std::optional<std::string> page, user, pass, agent;
    std::map<std::string, std::string> request_headers;
    std::optional<std::string> paired_audio, audio_ext, format_id, audio_format_id, info_json;
    std::map<std::string, std::string> paired_audio_headers;
    bool used_cookies = false;
    const std::string& link() const noexcept override { return url; }
    const std::optional<std::string>& download_page() const noexcept override { return page; }
    const std::map<std::string, std::string>& headers() const noexcept override { return request_headers; }
    const std::optional<std::string>& username() const noexcept override { return user; }
    const std::optional<std::string>& password() const noexcept override { return pass; }
    const std::optional<std::string>& user_agent() const noexcept override { return agent; }
    const std::optional<std::string>& paired_audio_link() const noexcept override { return paired_audio; }
    const std::optional<std::string>& paired_audio_ext() const noexcept override { return audio_ext; }
    const std::optional<std::string>& yt_dlp_format_id() const noexcept override { return format_id; }
    bool yt_dlp_used_cookies() const noexcept override { return used_cookies; }
    void validate_credentials() const override {
        if (ndm_is_valid_url(url.c_str()) != 1) throw std::invalid_argument("url is not valid");
    }
    static HttpDownloadCredentials from(const IHttpDownloadCredentials& value);
};

struct HttpDownloadItem final : IDownloadItem, IHttpDownloadCredentials {
    std::optional<std::string> user, pass, agent, paired_audio, audio_ext, format_id, audio_format_id, info_json;
    std::map<std::string, std::string> request_headers, paired_audio_headers;
    bool used_cookies = false, use_yt_dlp_fallback = false;
    int32_t retry_count = 0;
    std::string per_host_settings;
    std::optional<std::string> server_etag;
    const std::string& link() const noexcept override { return url; }
    const std::optional<std::string>& download_page() const noexcept override { return page; }
    const std::map<std::string, std::string>& headers() const noexcept override { return request_headers; }
    const std::optional<std::string>& username() const noexcept override { return user; }
    const std::optional<std::string>& password() const noexcept override { return pass; }
    const std::optional<std::string>& user_agent() const noexcept override { return agent; }
    const std::optional<std::string>& paired_audio_link() const noexcept override { return paired_audio; }
    const std::optional<std::string>& paired_audio_ext() const noexcept override { return audio_ext; }
    const std::optional<std::string>& yt_dlp_format_id() const noexcept override { return format_id; }
    bool yt_dlp_used_cookies() const noexcept override { return used_cookies; }
    void validate_credentials() const override { HttpDownloadCredentials::from(*this).validate_credentials(); }
    void validate_item() const override { validate_credentials(); }
    HttpDownloadItem copy() const { return *this; }
    void apply_credentials(const IHttpDownloadCredentials& credentials);
    static HttpDownloadItem create_with_credentials(const HttpDownloadCredentials& credentials,
        int64_t id, std::string folder, std::string name);
};

class YtDlpFallbackHandler {
public:
    using Progress = std::function<void(float)>;
    virtual ~YtDlpFallbackHandler() = default;
    virtual void download_to_file(const std::string& page_url, const std::optional<std::string>& format_id,
        const std::string& output_file, const std::optional<std::string>& user_agent,
        const std::string& process_id, const std::map<std::string, std::string>& headers,
        bool prefer_cookies, const std::optional<std::string>& info_json_path, Progress progress) = 0;
    virtual void cancel(const std::string& process_id) = 0;
};
class YtDlpFallbackBridge {
public:
    static void set_handler(std::shared_ptr<YtDlpFallbackHandler> handler);
    static std::shared_ptr<YtDlpFallbackHandler> handler();
private:
    static std::mutex mutex_;
    static std::shared_ptr<YtDlpFallbackHandler> handler_;
};

class HttpDownloadJob final : public DownloadJob {
public:
    using SaveState = std::function<void(const HttpDownloadItem&)>;
    HttpDownloadJob(std::shared_ptr<HttpDownloadItem> item, std::shared_ptr<HttpDownloaderClient> client,
        std::shared_ptr<DownloadDestination> destination, SaveState save = {});
    void actual_boot() override;
    void initialize_destination() override;
    void reset() override;
    void resume() override;
    void pause(std::string reason = "canceled") override;
    void save_state() override;
    std::shared_ptr<DownloadDestination> destination() override { return destination_; }
    int64_t downloaded_size() const override;
    void reload_settings() override {}
    std::shared_ptr<IDownloadItem> change_config(const std::function<void(IDownloadItem&)>& updater,
        std::shared_ptr<DownloadJobExtraConfig> extra = {}) override;
    void extra_configs_received(const DownloadJobExtraConfig&) override {}
private:
    std::shared_ptr<HttpDownloadItem> http_item_;
    std::shared_ptr<HttpDownloaderClient> client_;
    std::shared_ptr<DownloadDestination> destination_;
    SaveState save_;
    std::atomic_bool cancel_{false};
    std::atomic<int64_t> ranged_downloaded_{0};
    std::atomic_bool ranged_mode_{false};
    mutable std::mutex parts_mutex_;
    std::vector<RangedPart> ranged_parts_;
};

class HttpDownloader {
public:
    explicit HttpDownloader(std::shared_ptr<HttpDownloaderClient> client) : client_(std::move(client)) {
        if (!client_) throw std::invalid_argument("HTTP downloader requires a client");
    }
    bool accept(const IDownloadItem& item) const noexcept { return dynamic_cast<const HttpDownloadItem*>(&item) != nullptr; }
    std::shared_ptr<HttpDownloadJob> create_job(std::shared_ptr<HttpDownloadItem> item,
        std::shared_ptr<DownloadDestination> destination, HttpDownloadJob::SaveState save = {}) const;
private:
    std::shared_ptr<HttpDownloaderClient> client_;
};

} // namespace ndm

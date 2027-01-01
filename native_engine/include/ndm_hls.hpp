#pragma once

#include "ndm_http_download.hpp"
#include "ndm_parts.hpp"

#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <utility>
#include <vector>

namespace ndm {

class IHLSCredentials : public IHttpBasedDownloadCredentials {
public:
    ~IHLSCredentials() override = default;
};

struct HLSDownloadItem final : IDownloadItem, IHLSCredentials {
    std::map<std::string, std::string> request_headers;
    std::optional<std::string> user, pass, agent;
    std::optional<double> duration;
    bool remux_to_mp4 = true;
    const std::string& link() const noexcept override { return url; }
    const std::optional<std::string>& download_page() const noexcept override { return page; }
    const std::map<std::string, std::string>& headers() const noexcept override { return request_headers; }
    const std::optional<std::string>& username() const noexcept override { return user; }
    const std::optional<std::string>& password() const noexcept override { return pass; }
    const std::optional<std::string>& user_agent() const noexcept override { return agent; }
    void validate_credentials() const override;
    void validate_item() const override { validate_credentials(); }
    void apply_credentials(const IHttpBasedDownloadCredentials& credentials);
};

struct HLSDownloadJobExtraConfig final : DownloadJobExtraConfig {
    std::optional<std::string> manifest;
    bool remux_to_mp4 = false;
};

struct HLSResponseInfo final : IResponseInfo {
    struct Variant { int64_t bandwidth = 0; std::string resolution, codecs, link; };
    HttpResponseInfo http_response;
    std::vector<MediaSegment> segments;
    std::vector<Variant> variants;
    std::optional<std::string> init_segment_uri;
    std::optional<double> duration;
    int64_t media_sequence = 0;
    bool master = false;
    bool encrypted = false;
    bool is_successful() const noexcept override { return http_response.is_successful(); }
    bool requires_auth() const noexcept override { return http_response.requires_auth(); }
    bool requires_basic_auth() const noexcept override { return http_response.requires_basic_auth(); }
    bool resume_support() const noexcept override { return true; }
    bool is_web_page() const noexcept override { return http_response.is_web_page(); }
    static HLSResponseInfo parse(HttpResponseInfo response, const std::string& manifest);
};

class HLSPartDownloader {
public:
    HLSPartDownloader(MediaSegment& part, std::shared_ptr<DownloadDestination> destination,
        std::string base_url, HttpCredentials credentials, std::shared_ptr<HttpDownloaderClient> client)
        : part_(part), destination_(std::move(destination)), base_url_(std::move(base_url)),
          credentials_(std::move(credentials)), client_(std::move(client)) {}
    bool download();
private:
    MediaSegment& part_;
    std::shared_ptr<DownloadDestination> destination_;
    std::string base_url_;
    HttpCredentials credentials_;
    std::shared_ptr<HttpDownloaderClient> client_;
};

class HlsRemuxBridge {
public:
    using Remux = std::function<bool(const std::string&, const std::string&, int64_t)>;
    using Merge = std::function<bool(const std::string&, const std::string&, const std::string&, bool, int64_t)>;
    static void set_handlers(Remux remux, Merge merge);
    static bool remux_to_mp4(const std::string& input, const std::string& output, int64_t timeout_minutes);
    static bool merge_video_audio(const std::string& video, const std::string& audio,
        const std::string& output, bool mp4_output, int64_t timeout_minutes);
};

class HLSDownloadJob final : public DownloadJob {
public:
    HLSDownloadJob(std::shared_ptr<HLSDownloadItem> item, std::shared_ptr<HttpDownloaderClient> client,
        std::shared_ptr<SegmentedDownloadDestination> destination,
        std::function<void(const HLSDownloadItem&, const std::vector<MediaSegment>&)> save = {});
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
    void extra_configs_received(const DownloadJobExtraConfig& config) override;
    const std::vector<MediaSegment>& parts() const noexcept { return parts_; }
    void restore_completed_segments(std::map<int64_t, std::string> segment_urls) { completed_segments_ = std::move(segment_urls); }
private:
    std::string fetch_manifest(const std::string& url);
    std::shared_ptr<HLSDownloadItem> hls_item_;
    std::shared_ptr<HttpDownloaderClient> client_;
    std::shared_ptr<SegmentedDownloadDestination> destination_;
    std::function<void(const HLSDownloadItem&, const std::vector<MediaSegment>&)> save_;
    std::vector<MediaSegment> parts_;
    std::map<int64_t, std::string> completed_segments_;
    std::atomic_bool cancel_{false};
};

class HLSDownloader {
public:
    explicit HLSDownloader(std::shared_ptr<HttpDownloaderClient> client) : client_(std::move(client)) {
        if (!client_) throw std::invalid_argument("HLS downloader requires an HTTP client");
    }
    bool accept(const IDownloadItem& item) const noexcept { return dynamic_cast<const HLSDownloadItem*>(&item) != nullptr; }
    std::shared_ptr<HLSDownloadJob> create_job(std::shared_ptr<HLSDownloadItem> item,
        std::shared_ptr<SegmentedDownloadDestination> destination,
        std::function<void(const HLSDownloadItem&, const std::vector<MediaSegment>&)> save = {}) const;
private:
    std::shared_ptr<HttpDownloaderClient> client_;
};

} // namespace ndm

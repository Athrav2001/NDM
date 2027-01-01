#include "ndm_hls.hpp"

#include <array>
#include <atomic>
#include <charconv>
#include <chrono>
#include <cctype>
#include <filesystem>
#include <limits>
#include <mutex>
#include <sstream>
#include <stdexcept>
#include <thread>

namespace ndm {
namespace {
std::mutex remux_mutex;
HlsRemuxBridge::Remux remux_callback;
HlsRemuxBridge::Merge merge_callback;

std::string read_manifest(Connection<>& connection) {
    constexpr size_t maximum = 2U * 1024U * 1024U;
    if (connection.content_length() > static_cast<int64_t>(maximum)) throw std::runtime_error("HLS playlist exceeds maximum allowed size");
    std::string data;
    if (connection.content_length() > 0) data.reserve(static_cast<size_t>(connection.content_length()));
    std::array<uint8_t, 8192> buffer{};
    while (data.size() <= maximum) {
        const auto count = connection.read(buffer.data(), std::min(buffer.size(), maximum + 1U - data.size()));
        if (count < 0) break;
        if (count == 0) throw std::runtime_error("HLS response source returned no data");
        data.append(reinterpret_cast<const char*>(buffer.data()), static_cast<size_t>(count));
    }
    if (data.size() > maximum) throw std::runtime_error("HLS playlist exceeds maximum allowed size");
    return data;
}

std::vector<std::string> split_tabs(const std::string& line) {
    std::vector<std::string> values;
    size_t start = 0;
    while (true) {
        const auto tab = line.find('\t', start);
        values.push_back(line.substr(start, tab == std::string::npos ? tab : tab - start));
        if (tab == std::string::npos) return values;
        start = tab + 1;
    }
}
std::string lower_copy(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
DownloadJobStatus make_job_status(DownloadJobPhase phase, int32_t order, DownloadStatus status) {
    DownloadJobStatus result;
    result.phase = phase;
    result.order = order;
    result.download_status = status;
    return result;
}
}

void HLSDownloadItem::validate_credentials() const {
    if (ndm_is_valid_url(url.c_str()) != 1) throw std::invalid_argument("url is not valid");
}
void HLSDownloadItem::apply_credentials(const IHttpBasedDownloadCredentials& credentials) {
    url = credentials.link();
    page = credentials.download_page();
    request_headers = credentials.headers();
    user = credentials.username();
    pass = credentials.password();
    agent = credentials.user_agent();
}

HLSResponseInfo HLSResponseInfo::parse(HttpResponseInfo response, const std::string& manifest) {
    if (!response.is_successful()) throw std::runtime_error("HTTP response status " + std::to_string(response.status_code));
    const auto content_type = response.header("content-type");
    constexpr size_t maximum = 2U * 1024U * 1024U;
    if (content_type) {
        const auto semicolon = content_type->find(';');
        const auto media_type = lower_copy(content_type->substr(0, semicolon));
        const bool compatible = media_type == "application/x-mpegurl" || media_type == "application/vnd.apple.mpegurl";
        if (!compatible && (response.content_length < 0 || response.content_length > static_cast<int64_t>(maximum)))
            throw std::runtime_error("content type is not HLS compatible: " + *content_type);
    } else if (response.content_length < 0 || response.content_length > static_cast<int64_t>(maximum)) {
        throw std::runtime_error("HLS response has no content type and an invalid content length");
    }
    std::vector<char> out(2U * 1024U * 1024U + 1U);
    const auto parsed = ndm_parse_hls_playlist(manifest.c_str(), response.request_url.c_str(), out.data(), out.size());
    if (parsed != 0) throw std::runtime_error("cannot parse HLS playlist");
    HLSResponseInfo result;
    result.http_response = std::move(response);
    std::istringstream lines(out.data());
    std::string line;
    int64_t index = 0;
    while (std::getline(lines, line)) {
        const auto fields = split_tabs(line);
        if (fields.empty()) continue;
        if (fields[0] == "TYPE") {
            if (fields.size() > 1 && fields[1] == "MASTER") result.master = true;
            if (fields.size() > 3) result.encrypted = fields[3] == "1";
            if (fields.size() > 2) {
                try { result.duration = std::stod(fields[2]); } catch (...) { result.duration.reset(); }
            }
        } else if (fields[0] == "SEQ" && fields.size() > 1) {
            std::from_chars(fields[1].data(), fields[1].data() + fields[1].size(), result.media_sequence);
        } else if (fields[0] == "VARIANT" && fields.size() > 4) {
            Variant variant;
            variant.resolution = fields[1];
            std::from_chars(fields[2].data(), fields[2].data() + fields[2].size(), variant.bandwidth);
            variant.codecs = fields[3];
            variant.link = fields[4];
            result.variants.push_back(std::move(variant));
        } else if (fields[0] == "INIT" && fields.size() > 1) {
            result.init_segment_uri = fields[1];
        } else if (fields[0] == "SEG" && fields.size() > 1) {
            MediaSegment segment;
            segment.segment_index = result.media_sequence + index++;
            segment.link = fields[1];
            result.segments.push_back(std::move(segment));
        }
    }
    if (result.master) {
        if (result.variants.empty()) throw std::runtime_error("HLS master playlist has no media variants");
        return result;
    }
    if (result.segments.empty()) throw std::runtime_error("HLS playlist has no media segments");
    if (result.encrypted) throw std::runtime_error("encrypted HLS playlists are not supported");
    if (result.init_segment_uri) {
        MediaSegment init;
        init.segment_index = result.media_sequence > 0 ? result.media_sequence - 1 : 0;
        init.link = *result.init_segment_uri;
        result.segments.insert(result.segments.begin(), std::move(init));
    }
    return result;
}

bool HLSPartDownloader::download() {
    if (!client_ || !destination_ || part_.link.empty()) return false;
    part_.status = PartStatus::Connecting;
    auto credentials = credentials_;
    credentials.link = part_.link;
    try {
        auto connection = client_->connect(credentials);
        if (!connection.response_info().is_successful()) throw std::runtime_error("segment response status " + std::to_string(connection.response_info().status_code));
        auto writer = destination_->get_writer(part_.segment_index, 0, false);
        if (!writer) throw std::runtime_error("could not open HLS segment writer");
        std::array<uint8_t, 64U * 1024U> buffer{};
        part_.status = PartStatus::ReceivingData;
        while (true) {
            const auto count = connection.read(buffer.data(), buffer.size());
            if (count < 0) break;
            if (count == 0) throw std::runtime_error("HLS segment source returned no data");
            if (!writer->write(buffer.data(), static_cast<size_t>(count))) throw std::runtime_error("HLS segment write failed");
            part_.current += count;
        }
        connection.close();
        destination_->on_part_completed(part_.segment_index);
        part_.length = part_.current;
        part_.completed = true;
        part_.status = PartStatus::Completed;
        return true;
    } catch (...) {
        destination_->on_part_cancelled(part_.segment_index);
        part_.reset_current();
        part_.completed = false;
        part_.status = PartStatus::Canceled;
        return false;
    }
}

void HlsRemuxBridge::set_handlers(Remux remux, Merge merge) {
    std::lock_guard<std::mutex> lock(remux_mutex);
    remux_callback = std::move(remux);
    merge_callback = std::move(merge);
}
bool HlsRemuxBridge::remux_to_mp4(const std::string& input, const std::string& output, int64_t timeout_minutes) {
    Remux callback;
    { std::lock_guard<std::mutex> lock(remux_mutex); callback = remux_callback; }
    return callback && timeout_minutes > 0 && callback(input, output, timeout_minutes);
}
bool HlsRemuxBridge::merge_video_audio(const std::string& video, const std::string& audio,
    const std::string& output, bool mp4_output, int64_t timeout_minutes) {
    Merge callback;
    { std::lock_guard<std::mutex> lock(remux_mutex); callback = merge_callback; }
    return callback && timeout_minutes > 0 && callback(video, audio, output, mp4_output, timeout_minutes);
}

HLSDownloadJob::HLSDownloadJob(std::shared_ptr<HLSDownloadItem> item, std::shared_ptr<HttpDownloaderClient> client,
    std::shared_ptr<SegmentedDownloadDestination> destination,
    std::function<void(const HLSDownloadItem&, const std::vector<MediaSegment>&)> save)
    : DownloadJob(item), hls_item_(std::move(item)), client_(std::move(client)),
      destination_(std::move(destination)), save_(std::move(save)) {
    if (!client_ || !destination_) throw std::invalid_argument("HLS job needs client and segmented destination");
}
void HLSDownloadJob::actual_boot() { hls_item_->validate_item(); }
void HLSDownloadJob::initialize_destination() {
    if (!destination_) throw std::logic_error("HLS destination is not initialized");
}
std::string HLSDownloadJob::fetch_manifest(const std::string& url) {
    HttpCredentials credentials;
    credentials.link = url;
    credentials.headers = hls_item_->request_headers;
    credentials.username = hls_item_->user;
    credentials.password = hls_item_->pass;
    credentials.user_agent = hls_item_->agent;
    auto connection = client_->connect(credentials);
    const auto response = connection.response_info();
    auto manifest = read_manifest(connection);
    (void)HLSResponseInfo::parse(response, manifest);
    return manifest;
}
void HLSDownloadJob::reset() {
    cancel_.store(true);
    destination_->cleanup();
    parts_.clear();
    completed_segments_.clear();
    hls_item_->content_length = IDownloadItem::length_unknown;
    hls_item_->status = DownloadStatus::Added;
    hls_item_->duration.reset();
    hls_item_->start_time.reset();
    hls_item_->complete_time.reset();
    set_status(DownloadJobStatus{});
    save_state();
}
void HLSDownloadJob::resume() {
    ensure_booted();
    cancel_.store(false);
    set_status(make_job_status(DownloadJobPhase::Resuming, 0, DownloadStatus::Downloading));
    if (!hls_item_->start_time) {
        hls_item_->start_time = std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::system_clock::now().time_since_epoch()).count();
    }
    try {
        auto playlist_url = hls_item_->url;
        auto manifest = fetch_manifest(playlist_url);
        auto parse_playlist = [&](const std::string& body, const std::string& url) {
            HttpResponseInfo info;
            info.status_code = 200;
            info.request_url = url;
            info.content_length = static_cast<int64_t>(body.size());
            info.response_headers["content-type"] = "application/vnd.apple.mpegurl";
            return HLSResponseInfo::parse(std::move(info), body);
        };
        auto parsed = parse_playlist(manifest, playlist_url);
        if (parsed.master) {
            const auto best = std::max_element(parsed.variants.begin(), parsed.variants.end(),
                [](const auto& a, const auto& b) { return a.bandwidth < b.bandwidth; });
            if (best == parsed.variants.end()) throw std::runtime_error("HLS master playlist has no selectable variant");
            playlist_url = best->link;
            manifest = fetch_manifest(playlist_url);
            parsed = parse_playlist(manifest, playlist_url);
            if (parsed.master) throw std::runtime_error("nested HLS master playlists are not supported");
        }
        parts_ = std::move(parsed.segments);
        hls_item_->duration = parsed.duration;
        if (!destination_->prepare_file(0)) throw std::runtime_error("could not prepare HLS segment directory");
        HttpCredentials credentials;
        credentials.link = hls_item_->url;
        credentials.headers = hls_item_->request_headers;
        credentials.username = hls_item_->user;
        credentials.password = hls_item_->pass;
        credentials.user_agent = hls_item_->agent;
        std::atomic<size_t> next_part{0};
        std::atomic<bool> failed{false};
        std::mutex checkpoint_mutex, error_mutex;
        std::string part_error;
        const auto configured_workers = hls_item_->preferred_connection_count.value_or(4);
        const auto worker_count = std::min<size_t>(parts_.size(), static_cast<size_t>(std::clamp(configured_workers, 1, 32)));
        std::vector<std::thread> workers;
        workers.reserve(worker_count);
        for (size_t worker = 0; worker < worker_count; ++worker) {
            workers.emplace_back([&, this] {
                while (!cancel_.load() && !failed.load()) {
                    const auto part_index = next_part.fetch_add(1);
                    if (part_index >= parts_.size()) return;
                    auto part = parts_[part_index];
                    bool restored = false;
                    {
                        std::lock_guard<std::mutex> lock(checkpoint_mutex);
                        const auto checkpoint = completed_segments_.find(part.segment_index);
                        if (checkpoint != completed_segments_.end() && checkpoint->second == part.link) {
                            std::error_code ec;
                            const auto size = std::filesystem::file_size(destination_->part_path(part.segment_index), ec);
                            if (!ec && size > 0 && size <= static_cast<uintmax_t>(INT64_MAX)) {
                                part.current = static_cast<int64_t>(size);
                                part.length = part.current;
                                part.completed = true;
                                part.status = PartStatus::Completed;
                                restored = true;
                            } else completed_segments_.erase(part.segment_index);
                        }
                    }
                    if (!restored) {
                        HLSPartDownloader downloader(part, destination_, hls_item_->url, credentials, client_);
                        if (!downloader.download()) {
                            failed.store(true);
                            std::lock_guard<std::mutex> error_lock(error_mutex);
                            if (part_error.empty()) part_error = "HLS segment download failed";
                            return;
                        }
                    }
                    {
                        std::lock_guard<std::mutex> lock(checkpoint_mutex);
                        parts_[part_index] = std::move(part);
                        completed_segments_[parts_[part_index].segment_index] = parts_[part_index].link;
                        save_state();
                    }
                }
            });
        }
        for (auto& worker : workers) if (worker.joinable()) worker.join();
        if (failed.load()) throw std::runtime_error(part_error.empty() ? "HLS segment download failed" : part_error);
        if (cancel_.load()) throw std::runtime_error("download canceled");
        std::vector<int64_t> ids;
        std::vector<std::string> names;
        for (const auto& part : parts_) { ids.push_back(part.segment_index); names.push_back(std::to_string(part.segment_index)); }
        if (!destination_->assemble(ids, names, [](int32_t) {})) throw std::runtime_error("could not assemble HLS output");
        if (hls_item_->remux_to_mp4) {
            const auto source = std::filesystem::path(destination_->output_path());
            auto target = source;
            target.replace_extension(".mp4");
            const auto temp = source.parent_path() / (".ndm_remux_" + std::to_string(hls_item_->id) + ".mp4");
            std::error_code ec;
            std::filesystem::remove(temp, ec);
            if (HlsRemuxBridge::remux_to_mp4(source.string(), temp.string(), 30) &&
                std::filesystem::is_regular_file(temp, ec) && !ec && std::filesystem::file_size(temp, ec) > 0 && !ec) {
                std::filesystem::rename(temp, target, ec);
                if (!ec && target != source) {
                    std::filesystem::remove(source, ec);
                    hls_item_->name = target.filename().string();
                }
            } else {
                std::filesystem::remove(temp, ec);
            }
        }
        hls_item_->content_length = downloaded_size();
        hls_item_->status = DownloadStatus::Completed;
        hls_item_->complete_time = static_cast<int64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count());
        set_status(make_job_status(DownloadJobPhase::Finished, 3, DownloadStatus::Completed));
        save_state();
    } catch (const std::exception& error) {
        hls_item_->status = cancel_.load() ? DownloadStatus::Paused : DownloadStatus::Error;
        DownloadJobStatus state;
        state.phase = DownloadJobPhase::Canceled;
        state.order = 2;
        state.download_status = hls_item_->status;
        state.error = error.what();
        set_status(std::move(state));
        save_state();
    }
}
void HLSDownloadJob::pause(std::string reason) {
    cancel_.store(true);
    destination_->flush();
    hls_item_->status = DownloadStatus::Paused;
    DownloadJobStatus state;
    state.phase = DownloadJobPhase::Canceled;
    state.order = 2;
    state.download_status = DownloadStatus::Paused;
    state.error = std::move(reason);
    set_status(std::move(state));
    save_state();
}
void HLSDownloadJob::save_state() { if (save_) save_(*hls_item_, parts_); }
int64_t HLSDownloadJob::downloaded_size() const {
    int64_t total = 0;
    for (const auto& part : parts_) total += part.current;
    return total;
}
std::shared_ptr<IDownloadItem> HLSDownloadJob::change_config(const std::function<void(IDownloadItem&)>& updater,
    std::shared_ptr<DownloadJobExtraConfig> extra) {
    if (updater) updater(*hls_item_);
    if (extra) extra_configs_received(*extra);
    hls_item_->validate_item();
    save_state();
    return hls_item_;
}
void HLSDownloadJob::extra_configs_received(const DownloadJobExtraConfig& config) {
    if (const auto* hls = dynamic_cast<const HLSDownloadJobExtraConfig*>(&config)) {
        hls_item_->remux_to_mp4 = hls->remux_to_mp4;
        if (hls->manifest) {
            HttpResponseInfo response;
            response.status_code = 200;
            response.request_url = hls_item_->url;
            response.response_headers["content-type"] = "application/vnd.apple.mpegurl";
            try { parts_ = HLSResponseInfo::parse(std::move(response), *hls->manifest).segments; }
            catch (const std::exception&) { }
        }
    }
}
std::shared_ptr<HLSDownloadJob> HLSDownloader::create_job(std::shared_ptr<HLSDownloadItem> item,
    std::shared_ptr<SegmentedDownloadDestination> destination,
    std::function<void(const HLSDownloadItem&, const std::vector<MediaSegment>&)> save) const {
    return std::make_shared<HLSDownloadJob>(std::move(item), client_, std::move(destination), std::move(save));
}

} // namespace ndm

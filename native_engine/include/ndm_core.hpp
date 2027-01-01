#ifndef NDM_CORE_HPP
#define NDM_CORE_HPP

#include <atomic>
#include <cstdint>
#include <functional>
#include <map>
#include <memory>
#include <string>
#include <vector>

namespace ndm::core {

// ---- Common string / URL helpers ----
std::string trim(const std::string& s);
std::string to_lower(std::string s);
std::string extract_host(const std::string& url);
std::string strip_www(const std::string& host);
std::string resolve_url(const std::string& base_url, const std::string& ref);
bool wildcard_match(const std::string& text, const std::string& pattern);
std::string json_escape(const std::string& value);
std::string percent_decode(const std::string& in);
std::string url_encode(const std::string& in);
std::string truncate_utf8_bytes(const std::string& text, size_t max_bytes);

// Case-insensitive header map comparator
struct CaseInsensitiveLess {
    bool operator()(const std::string& a, const std::string& b) const;
};
using HeaderMap = std::map<std::string, std::string, CaseInsensitiveLess>;

HeaderMap parse_header_lines(const std::string& lines);
std::string format_header_lines(const HeaderMap& headers);

// ---- storage_io.cpp ----
struct ContentRangeInfo {
    int64_t start = -1;
    int64_t end = -1;
    int64_t total = -1;
};

bool parse_content_range(const std::string& header_value, ContentRangeInfo& out);
std::string sanitize_filename(const std::string& raw_name);
std::string extract_filename_from_disposition(const std::string& disposition);
std::string incomplete_part_filename(const std::string& filename, int64_t download_id);
// strategy: 0=AddNumbered, 1=Override, 2=Abort. Returns empty string on Abort.
std::string resolve_duplicate_path(const std::string& target_dir, const std::string& filename, int32_t strategy);
int64_t get_free_disk_bytes(const std::string& dir_path);
bool check_storage_space(int64_t required_bytes, int64_t free_bytes, int64_t safety_margin_bytes = 10LL * 1024 * 1024);
bool preallocate_file(const std::string& file_path, int64_t size_bytes);
bool atomic_write_file(const std::string& dest_path, const std::string& content);
bool read_entire_file(const std::string& file_path, std::string& out_content);
bool file_exists_on_disk(const std::string& file_path);
int64_t file_size_bytes(const std::string& file_path);
int64_t merge_segment_files(const std::string& dest_path, const std::vector<std::string>& part_paths);
std::string default_categories_tsv(const std::string& base_dir);
std::string match_category_ext(const std::string& filename, const std::string& url, const std::string& ext_map_lines);

// ---- http_engine.cpp ----
constexpr int64_t kSafeZoneSize = 128LL * 8192LL; // 1 MiB (OG PartSplitSupport.SAFE_ZONE_SIZE)

struct ByteRange {
    int64_t start = 0;
    int64_t end = 0;
};

std::vector<ByteRange> split_to_ranges(int64_t total_size, int64_t min_part_size, int64_t max_part_count);
bool split_part_midpoint(int64_t safe_zone, int64_t current_to, int64_t& out_reduced_to, int64_t& out_new_from);
bool validate_resume_metadata(const std::string& old_etag, const std::string& new_etag,
                              const std::string& old_last_mod, const std::string& new_last_mod,
                              int64_t old_size, int64_t new_size);
int32_t calc_retry_delay_ms(int32_t attempt_index, int32_t max_retries);
int64_t calc_eta_seconds(int64_t remaining_bytes, int64_t bytes_per_sec);

struct HttpRequest {
    int64_t download_id = 0;
    std::string method = "GET"; // "GET" or "HEAD"
    std::string url;
    HeaderMap headers;
    int64_t range_start = -1;
    int64_t range_end = -1;
    int32_t connect_timeout_ms = 20000;
    int32_t read_timeout_ms = 60000;
    int32_t max_redirects = 10;
    bool follow_redirects = true;
};

struct HttpResponse {
    int32_t status_code = 0;
    std::string final_url;
    HeaderMap headers;
    int64_t content_length = -1;
    int32_t error_code = 0;
    std::string error_message;

    std::string header(const std::string& key) const;
    bool accepts_byte_ranges() const;
};

// Streaming chunk callback: return false to abort transfer.
using HttpChunkCallback = std::function<bool(const uint8_t* data, size_t len)>;

// Abstract transport so Android uses JNI HttpURLConnection while Linux unit tests use real mocks.
using HttpTransportFn = std::function<HttpResponse(
    const HttpRequest& req,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const HttpChunkCallback& on_chunk
)>;

void set_http_transport_override(HttpTransportFn fn);
HttpResponse http_execute(
    const HttpRequest& req,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const HttpChunkCallback& on_chunk
);
bool http_fetch_text(
    int64_t download_id,
    const std::string& url,
    const HeaderMap& headers,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    std::string& out_body,
    HttpResponse* out_resp = nullptr
);
// Android JNI transport implemented in jni_bridge.cpp (returns error -100 on non-Android).
HttpResponse android_jni_http_execute(
    const HttpRequest& req,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const HttpChunkCallback& on_chunk
);

struct PartState {
    int32_t index = 1;
    int64_t start_byte = 0;
    int64_t end_byte = 0;
    int64_t downloaded_bytes = 0;
    int32_t status = 0; // 0=idle, 1=downloading, 2=completed, 3=paused, 4=failed
};

struct DownloadProgressSnapshot {
    int64_t downloaded = 0;
    int64_t total = 0;
    int64_t speed_bps = 0;
    int64_t eta_sec = -1;
    std::string status_text;
    std::vector<PartState> parts;
};

struct HttpDownloadOptions {
    int64_t download_id = 0;
    std::string url;
    std::string folder;
    std::string filename;
    HeaderMap headers;
    std::string user_agent;
    std::string referer;
    std::string username;
    std::string password;
    std::string etag;
    std::string last_modified;
    int64_t known_size = 0;
    int32_t threads = 8;
    int32_t max_retries = 3;
    int64_t speed_limit_bps = 0;
    int32_t duplicate_strategy = 0;
    bool append_part_ext = true;
    bool delete_part_on_cancel = false;
    bool dynamic_part_split = true;
    bool use_preallocate = true;
    // Optional yt-dlp paired audio (MP4 480p-1440p auto-merge)
    std::string paired_audio_url;
    std::string paired_audio_ext;
    HeaderMap paired_audio_headers;
    std::vector<PartState> existing_parts;
};

struct HttpDownloadResult {
    bool ok = false;
    bool cancelled = false;
    bool needs_ytdlp_fallback = false;
    std::string final_path;
    std::string final_name;
    std::string etag;
    std::string last_modified;
    int64_t total_bytes = 0;
    int32_t error_code = 0;
    std::string error_message;
    std::vector<PartState> parts;
};

// Token-bucket speed limiter shared across threads.
class SpeedLimiter {
public:
    explicit SpeedLimiter(int64_t bps = 0);
    void set_limit(int64_t bps);
    void throttle(size_t bytes, const std::shared_ptr<std::atomic_bool>& cancel_token);
private:
    std::atomic<int64_t> bps_{0};
    std::atomic<int64_t> next_time_ns_{0};
};

// OS glue hooks (implemented in jni_bridge.cpp, overridable for unit tests)
using FfmpegRemuxFn = std::function<bool(const std::string& input_ts, const std::string& output_mp4)>;
using FfmpegMergeVAFn = std::function<bool(const std::string& video_path, const std::string& audio_path, const std::string& output_path)>;
using YtDlpDownloadFn = std::function<bool(const std::string& page_url, const std::string& output_path, const std::string& user_agent, int64_t download_id, std::string& out_error)>;
using ForegroundNotifFn = std::function<void(int32_t active_count, const std::string& title, const std::string& text, int32_t progress_pct)>;

void set_ffmpeg_hooks(FfmpegRemuxFn remux_fn, FfmpegMergeVAFn merge_fn);
void set_ytdlp_download_hook(YtDlpDownloadFn fn);
void set_foreground_notif_hook(ForegroundNotifFn fn);
bool call_ffmpeg_remux(const std::string& input_ts, const std::string& output_mp4);
bool call_ffmpeg_merge_va(const std::string& video_path, const std::string& audio_path, const std::string& output_path);
bool call_ytdlp_download(const std::string& page_url, const std::string& output_path, const std::string& user_agent, int64_t download_id, std::string& out_error);
void call_foreground_notif(int32_t active_count, const std::string& title, const std::string& text, int32_t progress_pct);

HttpDownloadResult run_http_download(
    HttpDownloadOptions opts,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const std::function<void(const DownloadProgressSnapshot&)>& on_progress,
    SpeedLimiter* global_limiter = nullptr
);

// ---- hls_engine.cpp ----
struct HlsVariant {
    std::string resolution;
    int64_t bandwidth = 0;
    std::string codecs;
    std::string url;
};

struct HlsAudioTrack {
    std::string name;
    std::string language;
    std::string url;
};

struct HlsPlaylist {
    bool is_master = false;
    int64_t duration_sec = 0;
    int64_t media_sequence = 0;
    bool encrypted = false;
    std::string key_method;
    std::string key_uri;
    std::string key_iv_hex;
    std::string init_url;
    std::vector<HlsVariant> variants;
    std::vector<HlsAudioTrack> audio_tracks;
    std::vector<std::string> segments;
};

bool parse_hls_playlist(const std::string& text, const std::string& base_url, HlsPlaylist& out);
std::string format_hls_playlist_tsv(const HlsPlaylist& pl);
int64_t aes128_cbc_decrypt(const uint8_t* data, size_t data_len,
                           const uint8_t key[16], const uint8_t iv[16],
                           uint8_t* out_data, bool unpad_pkcs7);
int64_t aes128_cbc_decrypt_file(const std::string& in_path, const std::string& out_path,
                                const uint8_t key[16], const uint8_t iv[16]);

struct HlsDownloadOptions {
    int64_t download_id = 0;
    std::string url;
    std::string folder;
    std::string filename;
    HeaderMap headers;
    std::string user_agent;
    std::string referer;
    int32_t threads = 4;
    int32_t duplicate_strategy = 0;
    bool remux_to_mp4 = true;
    int64_t speed_limit_bps = 0;
};

HttpDownloadResult run_hls_download(
    HlsDownloadOptions opts,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const std::function<void(const DownloadProgressSnapshot&)>& on_progress,
    SpeedLimiter* global_limiter = nullptr
);

// ---- extractors.cpp ----
bool is_valid_url(const std::string& url);
std::vector<std::string> extract_urls(const std::string& text);
struct CurlCredentials {
    std::string url;
    HeaderMap headers;
    std::string user;
    std::string pass;
};
bool parse_curl(const std::string& curl_cmd, CurlCredentials& out);
std::string generate_curl(const std::string& url, const HeaderMap& headers,
                          const std::string& user, const std::string& pass);
std::vector<std::string> expand_batch_wildcard(const std::string& template_url,
                                               int32_t from_val, int32_t to_val,
                                               int32_t len_mode, int32_t custom_len);

// ---- browser_core.cpp ----
void adblock_clear_rules();
int32_t adblock_load_rules(const std::string& rules_text);
int32_t adblock_append_rules(const std::string& rules_text);
int32_t adblock_rule_count();
bool adblock_should_block(const std::string& url);
bool adblock_should_block_ex(const std::string& request_url, const std::string& page_url, bool is_main_frame);
std::string resolve_browser_input(const std::string& input, int32_t engine_id);
struct ClassifiedMedia {
    std::string group;
    std::string format;
    std::string title;
    bool has_video = false;
    bool has_audio = false;
    bool auto_merge = false;
};
bool classify_media_url(const std::string& url, ClassifiedMedia& out);
bool extract_media_quality(const std::string& url, std::string& out_label);
std::string favicon_url_for_page(const std::string& page_url);
bool should_fallback_to_ytdlp(const std::string& url, int32_t http_status, const std::string& content_type);

// ---- download_runtime.cpp ----
bool should_keep_alive_service(int32_t active_downloads, int32_t merging_count, int32_t ytdlp_extracting);

} // namespace ndm::core

#endif // NDM_CORE_HPP

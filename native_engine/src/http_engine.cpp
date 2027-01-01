#include "ndm_core.hpp"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <sstream>
#include <thread>
#include <unordered_set>
#include <vector>

namespace ndm::core {

namespace {

std::mutex g_hooks_mutex;
HttpTransportFn g_transport_override;
FfmpegRemuxFn g_ffmpeg_remux;
FfmpegMergeVAFn g_ffmpeg_merge_va;
YtDlpDownloadFn g_ytdlp_download;
ForegroundNotifFn g_foreground_notif;

int64_t now_ns() {
    return std::chrono::duration_cast<std::chrono::nanoseconds>(
               std::chrono::steady_clock::now().time_since_epoch())
        .count();
}

std::string base64_encode(const std::string& in) {
    static constexpr char kTable[] =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    out.reserve(((in.size() + 2) / 3) * 4);
    int val = 0;
    int valb = -6;
    for (unsigned char c : in) {
        val = (val << 8) + c;
        valb += 8;
        while (valb >= 0) {
            out.push_back(kTable[(val >> valb) & 0x3F]);
            valb -= 6;
        }
    }
    if (valb > -6) out.push_back(kTable[((val << 8) >> (valb + 8)) & 0x3F]);
    while (out.size() % 4) out.push_back('=');
    return out;
}

bool is_redirect_status(int32_t status) {
    return status == 301 || status == 302 || status == 303 || status == 307 || status == 308;
}

std::string guess_filename_from_url(const std::string& url) {
    std::string clean = url;
    const size_t q = clean.find_first_of("?#");
    if (q != std::string::npos) clean = clean.substr(0, q);
    const size_t slash = clean.rfind('/');
    if (slash == std::string::npos || slash + 1 >= clean.size()) return "download.bin";
    return sanitize_filename(percent_decode(clean.substr(slash + 1)));
}

HeaderMap build_request_headers(const HttpDownloadOptions& opts) {
    HeaderMap hdrs = opts.headers;
    if (!opts.user_agent.empty() && hdrs.find("User-Agent") == hdrs.end()) {
        hdrs["User-Agent"] = trim(opts.user_agent);
    }
    if (!opts.referer.empty() && hdrs.find("Referer") == hdrs.end()) {
        hdrs["Referer"] = trim(opts.referer);
    }
    if (!opts.username.empty() && hdrs.find("Authorization") == hdrs.end()) {
        hdrs["Authorization"] = "Basic " + base64_encode(opts.username + ":" + opts.password);
    }
    return hdrs;
}

} // namespace

// ---- HttpResponse ----
std::string HttpResponse::header(const std::string& key) const {
    const auto it = headers.find(key);
    return it == headers.end() ? "" : it->second;
}

bool HttpResponse::accepts_byte_ranges() const {
    const std::string ar = to_lower(trim(header("Accept-Ranges")));
    if (ar == "bytes") return true;
    const std::string cr = header("Content-Range");
    return !cr.empty();
}

// ---- Global Hooks ----
void set_http_transport_override(HttpTransportFn fn) {
    std::lock_guard<std::mutex> lock(g_hooks_mutex);
    g_transport_override = std::move(fn);
}

void set_ffmpeg_hooks(FfmpegRemuxFn remux_fn, FfmpegMergeVAFn merge_fn) {
    std::lock_guard<std::mutex> lock(g_hooks_mutex);
    g_ffmpeg_remux = std::move(remux_fn);
    g_ffmpeg_merge_va = std::move(merge_fn);
}

void set_ytdlp_download_hook(YtDlpDownloadFn fn) {
    std::lock_guard<std::mutex> lock(g_hooks_mutex);
    g_ytdlp_download = std::move(fn);
}

void set_foreground_notif_hook(ForegroundNotifFn fn) {
    std::lock_guard<std::mutex> lock(g_hooks_mutex);
    g_foreground_notif = std::move(fn);
}

bool call_ffmpeg_remux(const std::string& input_ts, const std::string& output_mp4) {
    FfmpegRemuxFn fn;
    {
        std::lock_guard<std::mutex> lock(g_hooks_mutex);
        fn = g_ffmpeg_remux;
    }
    return fn ? fn(input_ts, output_mp4) : false;
}

bool call_ffmpeg_merge_va(const std::string& video_path, const std::string& audio_path, const std::string& output_path) {
    FfmpegMergeVAFn fn;
    {
        std::lock_guard<std::mutex> lock(g_hooks_mutex);
        fn = g_ffmpeg_merge_va;
    }
    return fn ? fn(video_path, audio_path, output_path) : false;
}

bool call_ytdlp_download(const std::string& page_url, const std::string& output_path,
                         const std::string& user_agent, int64_t download_id, std::string& out_error) {
    YtDlpDownloadFn fn;
    {
        std::lock_guard<std::mutex> lock(g_hooks_mutex);
        fn = g_ytdlp_download;
    }
    if (!fn) {
        out_error = "yt-dlp bridge not registered";
        return false;
    }
    return fn(page_url, output_path, user_agent, download_id, out_error);
}

void call_foreground_notif(int32_t active_count, const std::string& title,
                           const std::string& text, int32_t progress_pct) {
    ForegroundNotifFn fn;
    {
        std::lock_guard<std::mutex> lock(g_hooks_mutex);
        fn = g_foreground_notif;
    }
    if (fn) fn(active_count, title, text, progress_pct);
}

// ---- Core Math (OG SplitToRange / PartSplitSupport / Resume / Retry / ETA) ----
std::vector<ByteRange> split_to_ranges(int64_t total_size, int64_t min_part_size, int64_t max_part_count) {
    std::vector<ByteRange> out;
    if (total_size < 1 || min_part_size < 1 || max_part_count < 1) return out;
    const int64_t min_parts = (total_size + min_part_size - 1) / min_part_size;
    const int64_t actual = std::min(max_part_count, min_parts);
    const int64_t ideal = total_size / actual;
    const int64_t rem = total_size % actual;
    out.reserve(static_cast<size_t>(actual));
    int64_t start = 0;
    for (int64_t i = 0; i < actual; ++i) {
        int64_t end = start + ideal - 1 + (i < rem ? 1 : 0);
        out.push_back({start, end});
        start = end + 1;
    }
    return out;
}

bool split_part_midpoint(int64_t safe_zone, int64_t current_to, int64_t& out_reduced_to, int64_t& out_new_from) {
    if (current_to <= safe_zone) return false;
    const int64_t delta = current_to - safe_zone;
    if (delta < kSafeZoneSize) return false;
    const int64_t mid = safe_zone + (delta / 2) + (delta % 2);
    if (mid + 1 > current_to) return false;
    out_reduced_to = mid;
    out_new_from = mid + 1;
    return true;
}

bool validate_resume_metadata(const std::string& old_etag, const std::string& new_etag,
                              const std::string& old_last_mod, const std::string& new_last_mod,
                              int64_t old_size, int64_t new_size) {
    if (old_size > 0 && new_size > 0 && old_size != new_size) return false;
    if (!old_etag.empty() && !new_etag.empty() && old_etag != new_etag) return false;
    if (!old_last_mod.empty() && !new_last_mod.empty() && old_last_mod != new_last_mod) return false;
    return true;
}

int32_t calc_retry_delay_ms(int32_t attempt_index, int32_t max_retries) {
    if (max_retries <= 0 || attempt_index >= max_retries) return -1;
    if (attempt_index < 0) attempt_index = 0;
    const int32_t shift = std::min(attempt_index, 5);
    return std::min<int32_t>(500 * (1 << shift), 15000);
}

int64_t calc_eta_seconds(int64_t remaining_bytes, int64_t bytes_per_sec) {
    if (remaining_bytes <= 0) return 0;
    if (bytes_per_sec <= 0) return -1;
    return (remaining_bytes + bytes_per_sec - 1) / bytes_per_sec;
}

// ---- SpeedLimiter ----
SpeedLimiter::SpeedLimiter(int64_t bps) : bps_(bps > 0 ? bps : 0), next_time_ns_(now_ns()) {}

void SpeedLimiter::set_limit(int64_t bps) {
    bps_.store(bps > 0 ? bps : 0);
}

void SpeedLimiter::throttle(size_t bytes, const std::shared_ptr<std::atomic_bool>& cancel_token) {
    const int64_t limit = bps_.load();
    if (limit <= 0 || bytes == 0) return;
    const int64_t need_ns = (static_cast<int64_t>(bytes) * 1'000'000'000LL) / limit;
    int64_t current = now_ns();
    int64_t expected = next_time_ns_.load();
    int64_t target = 0;
    do {
        const int64_t base = std::max(current, expected);
        target = base + need_ns;
    } while (!next_time_ns_.compare_exchange_weak(expected, target));

    const int64_t wait_ns = target - current;
    if (wait_ns <= 0) return;
    const int64_t capped_ns = std::min<int64_t>(wait_ns, 250'000'000LL);
    int64_t slept = 0;
    while (slept < capped_ns) {
        if (cancel_token && cancel_token->load()) break;
        const int64_t slice = std::min<int64_t>(20'000'000LL, capped_ns - slept);
        std::this_thread::sleep_for(std::chrono::nanoseconds(slice));
        slept += slice;
    }
}

// ---- HTTP execution with explicit cross-protocol redirect handling (Day-1 fix [c]) ----
HttpResponse http_execute(
    const HttpRequest& req,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const HttpChunkCallback& on_chunk
) {
    HttpTransportFn transport;
    {
        std::lock_guard<std::mutex> lock(g_hooks_mutex);
        transport = g_transport_override;
    }

    HttpRequest current = req;
    // Normalize & strictly trim request headers (Day-1 fix [a])
    HeaderMap cleaned;
    for (const auto& [k, v] : current.headers) {
        const std::string tk = trim(k);
        const std::string tv = trim(v);
        if (!tk.empty() && !tv.empty()) cleaned[tk] = tv;
    }
    current.headers = std::move(cleaned);
    current.follow_redirects = false; // Always handle redirects explicitly (supports http <-> https!)

    std::unordered_set<std::string> visited;
    const int32_t max_hops = std::max<int32_t>(0, req.max_redirects);

    for (int32_t hop = 0; hop <= max_hops; ++hop) {
        if (cancel_token && cancel_token->load()) {
            HttpResponse cancelled;
            cancelled.error_code = -999;
            cancelled.error_message = "cancelled";
            cancelled.final_url = current.url;
            return cancelled;
        }
        if (!visited.insert(current.url).second) {
            HttpResponse loop;
            loop.error_code = -310;
            loop.error_message = "redirect loop detected";
            loop.final_url = current.url;
            return loop;
        }

        HttpResponse resp = transport
            ? transport(current, cancel_token, on_chunk)
            : android_jni_http_execute(current, cancel_token, on_chunk);

        if (resp.final_url.empty()) resp.final_url = current.url;

        if (req.follow_redirects && is_redirect_status(resp.status_code)) {
            const std::string loc = trim(resp.header("Location"));
            if (!loc.empty() && hop < max_hops) {
                const std::string next_url = resolve_url(current.url, loc);
                const std::string prev_host = strip_www(extract_host(current.url));
                const std::string next_host = strip_www(extract_host(next_url));
                if (prev_host != next_host) {
                    current.headers.erase("Authorization");
                    current.headers.erase("Cookie");
                }
                if (resp.status_code == 303) {
                    current.method = "GET";
                }
                current.url = next_url;
                continue;
            }
        }
        return resp;
    }

    HttpResponse too_many;
    too_many.error_code = -311;
    too_many.error_message = "too many redirects";
    too_many.final_url = current.url;
    return too_many;
}

bool http_fetch_text(
    int64_t download_id,
    const std::string& url,
    const HeaderMap& headers,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    std::string& out_body,
    HttpResponse* out_resp
) {
    out_body.clear();
    HttpRequest req;
    req.download_id = download_id;
    req.method = "GET";
    req.url = url;
    req.headers = headers;

    const HttpResponse resp = http_execute(
        req,
        cancel_token,
        [&](const uint8_t* data, size_t len) -> bool {
            if (cancel_token && cancel_token->load()) return false;
            out_body.append(reinterpret_cast<const char*>(data), len);
            return true;
        }
    );
    if (out_resp) *out_resp = resp;
    return resp.error_code == 0 && resp.status_code >= 200 && resp.status_code < 400;
}

// ---- Full HTTP Download Engine (Single + Multi-Thread + Resume + Auto-Merge) ----
HttpDownloadResult run_http_download(
    HttpDownloadOptions opts,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const std::function<void(const DownloadProgressSnapshot&)>& on_progress,
    SpeedLimiter* global_limiter
) {
    HttpDownloadResult result;
    result.etag = opts.etag;
    result.last_modified = opts.last_modified;
    result.parts = opts.existing_parts;

    auto is_cancelled = [&]() {
        return cancel_token && cancel_token->load();
    };

    if (opts.url.empty() || opts.folder.empty()) {
        result.error_code = -1;
        result.error_message = "invalid URL or destination folder";
        return result;
    }

    if (opts.filename.empty()) {
        opts.filename = guess_filename_from_url(opts.url);
    }
    opts.filename = sanitize_filename(opts.filename);

    std::error_code ec;
    std::filesystem::create_directories(opts.folder, ec);

    const HeaderMap base_headers = build_request_headers(opts);
    SpeedLimiter item_limiter(opts.speed_limit_bps);

    // 1. Probe metadata with HEAD (fall back gracefully if server rejects HEAD)
    int64_t total_bytes = opts.known_size;
    bool accept_ranges = false;
    std::string new_etag;
    std::string new_last_mod;
    std::string content_disposition;
    std::string content_type;
    std::string effective_url = opts.url;
    int32_t head_status = 0;

    {
        HttpRequest head_req;
        head_req.download_id = opts.download_id;
        head_req.method = "HEAD";
        head_req.url = opts.url;
        head_req.headers = base_headers;

        const HttpResponse head_resp = http_execute(head_req, cancel_token, nullptr);
        if (is_cancelled()) {
            result.cancelled = true;
            return result;
        }
        if (head_resp.error_code == 0 && head_resp.status_code > 0) {
            head_status = head_resp.status_code;
            if (!head_resp.final_url.empty()) effective_url = head_resp.final_url;
            if (head_resp.content_length > 0) total_bytes = head_resp.content_length;
            accept_ranges = head_resp.accepts_byte_ranges();
            new_etag = head_resp.header("ETag");
            new_last_mod = head_resp.header("Last-Modified");
            content_disposition = head_resp.header("Content-Disposition");
            content_type = head_resp.header("Content-Type");
        }
    }

    // 2. Auto-extract filename from RFC 5987 Content-Disposition
    if (opts.existing_parts.empty() && !content_disposition.empty()) {
        const std::string extracted = extract_filename_from_disposition(content_disposition);
        if (!extracted.empty()) opts.filename = extracted;
    }

    // 3. OG AndroidYtDlpFallbackHandler check & execution
    if (head_status > 0 && should_fallback_to_ytdlp(effective_url, head_status, content_type)) {
        result.needs_ytdlp_fallback = true;
        const std::string dest = resolve_duplicate_path(opts.folder, opts.filename, opts.duplicate_strategy);
        if (dest.empty()) {
            result.error_code = 1;
            result.error_message = "aborted: file already exists";
            return result;
        }
        std::string ytdlp_err;
        if (call_ytdlp_download(opts.url, dest, opts.user_agent, opts.download_id, ytdlp_err)) {
            result.ok = true;
            result.final_path = dest;
            result.final_name = std::filesystem::path(dest).filename().string();
            result.total_bytes = std::max<int64_t>(0, file_size_bytes(dest));
            return result;
        }
        result.error_code = -50;
        result.error_message = ytdlp_err;
        return result;
    }

    // 4. Resume metadata validation (OG FileChangedException)
    const bool has_existing = !opts.existing_parts.empty();
    if (has_existing && !validate_resume_metadata(opts.etag, new_etag, opts.last_modified, new_last_mod, opts.known_size, total_bytes)) {
        opts.existing_parts.clear();
        result.parts.clear();
        const std::string old_work = opts.folder + "/" + (opts.append_part_ext ? incomplete_part_filename(opts.filename, opts.download_id) : opts.filename);
        std::filesystem::remove(old_work, ec);
        std::filesystem::remove_all(old_work + "_segs", ec);
    }

    if (!new_etag.empty()) result.etag = new_etag;
    if (!new_last_mod.empty()) result.last_modified = new_last_mod;

    // 5. Duplicate resolution
    const std::string resolved_path = has_existing
        ? (opts.folder + "/" + opts.filename)
        : resolve_duplicate_path(opts.folder, opts.filename, opts.duplicate_strategy);
    if (resolved_path.empty()) {
        result.error_code = 1;
        result.error_message = "aborted: file already exists";
        return result;
    }

    const std::string final_name = std::filesystem::path(resolved_path).filename().string();
    const std::string work_path = opts.append_part_ext
        ? (opts.folder + "/" + incomplete_part_filename(final_name, opts.download_id))
        : resolved_path;

    // 6. Storage space check (POSIX statvfs)
    if (total_bytes > 0) {
        int64_t already = 0;
        for (const auto& p : opts.existing_parts) already += p.downloaded_bytes;
        const int64_t remaining = std::max<int64_t>(0, total_bytes - already);
        const int64_t free_bytes = get_free_disk_bytes(opts.folder);
        if (!check_storage_space(remaining, free_bytes)) {
            result.error_code = -28;
            result.error_message = "insufficient storage space";
            return result;
        }
    }

    // 7. Determine single vs multi-thread execution
    const int32_t thread_count = (accept_ranges && total_bytes >= 256 * 1024 && opts.threads > 1)
        ? std::clamp<int32_t>(opts.threads, 1, 32)
        : 1;

    const auto start_clock = std::chrono::steady_clock::now();
    std::atomic<int64_t> last_emit_ms{0};
    std::atomic<int64_t> last_bytes{0};

    auto emit_progress = [&](int64_t received, const std::string& status_text, const std::vector<PartState>& parts, bool force) {
        if (!on_progress) return;
        const int64_t elapsed_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::steady_clock::now() - start_clock).count();
        const int64_t prev_emit = last_emit_ms.load();
        if (!force && elapsed_ms - prev_emit < 250) return;
        last_emit_ms.store(elapsed_ms);

        const int64_t dt_ms = std::max<int64_t>(1, elapsed_ms - prev_emit);
        const int64_t prev_b = last_bytes.exchange(received);
        const int64_t delta_b = std::max<int64_t>(0, received - prev_b);
        const int64_t bps = (delta_b * 1000LL) / dt_ms;

        DownloadProgressSnapshot snap;
        snap.downloaded = received;
        snap.total = total_bytes;
        snap.speed_bps = bps;
        snap.eta_sec = total_bytes > 0 ? calc_eta_seconds(total_bytes - received, bps) : -1;
        snap.status_text = status_text;
        snap.parts = parts;
        on_progress(snap);
    };

    if (thread_count == 1) {
        // ---- Single-stream download with exact resume + retry backoff ----
        int64_t existing_len = file_exists_on_disk(work_path) ? std::max<int64_t>(0, file_size_bytes(work_path)) : 0;
        if (existing_len == 0 && opts.use_preallocate && total_bytes > 0) {
            preallocate_file(work_path, total_bytes);
        }

        int32_t attempt = 0;
        bool stream_ok = false;
        std::string last_err;
        int32_t last_code = -1;

        while (!is_cancelled()) {
            const int64_t resume_from = (accept_ranges && existing_len > 0 && (total_bytes == 0 || existing_len < total_bytes))
                ? existing_len
                : -1;
            const bool append_mode = (resume_from > 0);
            std::ofstream out(work_path, std::ios::binary | (append_mode ? std::ios::app : std::ios::trunc));
            if (!out.is_open()) {
                result.error_code = -5;
                result.error_message = "cannot open output file";
                return result;
            }

            int64_t received = append_mode ? resume_from : 0;
            HttpRequest get_req;
            get_req.download_id = opts.download_id;
            get_req.method = "GET";
            get_req.url = effective_url;
            get_req.headers = base_headers;
            if (resume_from > 0) get_req.range_start = resume_from;

            const HttpResponse resp = http_execute(
                get_req,
                cancel_token,
                [&](const uint8_t* data, size_t len) -> bool {
                    if (is_cancelled()) return false;
                    item_limiter.throttle(len, cancel_token);
                    if (global_limiter) global_limiter->throttle(len, cancel_token);
                    if (is_cancelled()) return false;
                    out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(len));
                    if (!out.good()) return false;
                    received += static_cast<int64_t>(len);
                    PartState ps{1, 0, total_bytes > 0 ? total_bytes - 1 : 0, received, 1};
                    emit_progress(received, "Downloading", {ps}, false);
                    return true;
                }
            );
            out.flush();
            out.close();
            existing_len = received;

            if (is_cancelled()) {
                if (opts.delete_part_on_cancel) std::filesystem::remove(work_path, ec);
                result.cancelled = true;
                result.parts = {{1, 0, total_bytes > 0 ? total_bytes - 1 : 0, received, 3}};
                return result;
            }

            if (resp.error_code == 0 && (resp.status_code == 200 || resp.status_code == 206)) {
                if (total_bytes <= 0 && resp.content_length > 0) total_bytes = resp.content_length;
                if (resp.status_code == 200 && opts.existing_parts.empty()) {
                    const std::string cd = resp.header("Content-Disposition");
                    if (!cd.empty() && opts.filename == guess_filename_from_url(opts.url)) {
                        const std::string extracted = extract_filename_from_disposition(cd);
                        if (!extracted.empty()) opts.filename = extracted;
                    }
                }
                result.parts = {{1, 0, total_bytes > 0 ? total_bytes - 1 : received - 1, received, 2}};
                emit_progress(received, "Completed", result.parts, true);
                stream_ok = true;
                break;
            }

            last_code = resp.error_code != 0 ? resp.error_code : resp.status_code;
            last_err = resp.error_message.empty() ? ("HTTP " + std::to_string(resp.status_code)) : resp.error_message;
            const int32_t delay_ms = calc_retry_delay_ms(attempt, opts.max_retries);
            if (delay_ms < 0) break;
            ++attempt;
            emit_progress(received, "Retry " + std::to_string(attempt) + "/" + std::to_string(opts.max_retries),
                          {{1, 0, total_bytes > 0 ? total_bytes - 1 : 0, received, 4}}, true);
            std::this_thread::sleep_for(std::chrono::milliseconds(delay_ms));
        }

        if (!stream_ok) {
            result.error_code = last_code;
            result.error_message = last_err;
            return result;
        }
    } else {
        // ---- Multi-thread segmented download with race-free per-part files ----
        const std::string seg_dir = work_path + "_segs";
        std::filesystem::create_directories(seg_dir, ec);

        std::vector<PartState> parts;
        if (static_cast<int32_t>(opts.existing_parts.size()) == thread_count) {
            parts = opts.existing_parts;
        } else {
            const auto ranges = split_to_ranges(total_bytes, 1, thread_count);
            parts.reserve(ranges.size());
            for (size_t i = 0; i < ranges.size(); ++i) {
                parts.push_back({static_cast<int32_t>(i + 1), ranges[i].start, ranges[i].end, 0, 0});
            }
        }

        const size_t n = parts.size();
        std::vector<std::string> seg_paths(n);
        std::vector<std::atomic<int64_t>> part_done(n);
        std::vector<std::atomic<int32_t>> part_status(n);
        for (size_t i = 0; i < n; ++i) {
            seg_paths[i] = seg_dir + "/part_" + std::to_string(i) + ".bin";
            const int64_t part_total = parts[i].end_byte - parts[i].start_byte + 1;
            const int64_t on_disk = file_exists_on_disk(seg_paths[i]) ? std::max<int64_t>(0, file_size_bytes(seg_paths[i])) : 0;
            part_done[i].store(std::min(on_disk, part_total));
            part_status[i].store(part_done[i].load() >= part_total ? 2 : 0);
        }

        std::atomic<bool> failed{false};
        std::mutex err_mutex;
        std::string first_err;
        int32_t first_code = -1;

        std::vector<std::thread> workers;
        workers.reserve(n);
        for (size_t i = 0; i < n; ++i) {
            workers.emplace_back([&, i]() {
                const int64_t part_start = parts[i].start_byte;
                const int64_t part_end = parts[i].end_byte;
                const int64_t part_total = part_end - part_start + 1;
                if (part_done[i].load() >= part_total) {
                    part_status[i].store(2);
                    return;
                }

                int32_t attempt = 0;
                while (!is_cancelled() && !failed.load()) {
                    const int64_t have = part_done[i].load();
                    const int64_t req_start = part_start + have;
                    std::ofstream out(seg_paths[i], std::ios::binary | (have > 0 ? std::ios::app : std::ios::trunc));
                    if (!out.is_open()) {
                        std::lock_guard<std::mutex> lock(err_mutex);
                        if (!failed.exchange(true)) {
                            first_code = -5;
                            first_err = "cannot open segment file";
                        }
                        part_status[i].store(4);
                        return;
                    }

                    part_status[i].store(1);
                    HttpRequest get_req;
                    get_req.download_id = opts.download_id;
                    get_req.method = "GET";
                    get_req.url = effective_url;
                    get_req.headers = base_headers;
                    get_req.range_start = req_start;
                    get_req.range_end = part_end;

                    int64_t local_done = have;
                    const HttpResponse resp = http_execute(
                        get_req,
                        cancel_token,
                        [&](const uint8_t* data, size_t len) -> bool {
                            if (is_cancelled() || failed.load()) return false;
                            item_limiter.throttle(len, cancel_token);
                            if (global_limiter) global_limiter->throttle(len, cancel_token);
                            if (is_cancelled() || failed.load()) return false;
                            out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(len));
                            if (!out.good()) return false;
                            local_done += static_cast<int64_t>(len);
                            part_done[i].store(local_done);

                            int64_t sum = 0;
                            std::vector<PartState> snap_parts(n);
                            for (size_t k = 0; k < n; ++k) {
                                const int64_t kd = part_done[k].load();
                                sum += kd;
                                snap_parts[k] = {parts[k].index, parts[k].start_byte, parts[k].end_byte, kd, part_status[k].load()};
                            }
                            emit_progress(sum, "Downloading", snap_parts, false);
                            return true;
                        }
                    );
                    out.flush();
                    out.close();

                    if (is_cancelled() || failed.load()) {
                        part_status[i].store(3);
                        return;
                    }
                    if (resp.error_code == 0 && (resp.status_code == 206 || resp.status_code == 200)) {
                        part_status[i].store(2);
                        return;
                    }

                    const int32_t delay_ms = calc_retry_delay_ms(attempt, opts.max_retries);
                    if (delay_ms < 0) {
                        part_status[i].store(4);
                        std::lock_guard<std::mutex> lock(err_mutex);
                        if (!failed.exchange(true)) {
                            first_code = resp.error_code != 0 ? resp.error_code : resp.status_code;
                            first_err = resp.error_message.empty() ? ("HTTP " + std::to_string(resp.status_code)) : resp.error_message;
                        }
                        return;
                    }
                    ++attempt;
                    std::this_thread::sleep_for(std::chrono::milliseconds(delay_ms));
                }
            });
        }
        for (auto& w : workers) w.join();

        result.parts.resize(n);
        for (size_t i = 0; i < n; ++i) {
            result.parts[i] = {parts[i].index, parts[i].start_byte, parts[i].end_byte, part_done[i].load(), part_status[i].load()};
        }

        if (is_cancelled()) {
            if (opts.delete_part_on_cancel) std::filesystem::remove_all(seg_dir, ec);
            result.cancelled = true;
            return result;
        }
        if (failed.load()) {
            result.error_code = first_code;
            result.error_message = first_err;
            return result;
        }

        emit_progress(total_bytes, "Merging parts", result.parts, true);
        const int64_t merged = merge_segment_files(work_path, seg_paths);
        if (merged < 0) {
            result.error_code = static_cast<int32_t>(merged);
            result.error_message = "segment merge failed";
            return result;
        }
        std::filesystem::remove_all(seg_dir, ec);
    }

    // 8. Finalize .part -> final path
    if (work_path != resolved_path && file_exists_on_disk(work_path)) {
        std::filesystem::remove(resolved_path, ec);
        std::filesystem::rename(work_path, resolved_path, ec);
        if (ec) {
            result.error_code = -6;
            result.error_message = "failed to finalize downloaded file";
            return result;
        }
    }

    std::string output_path = resolved_path;

    // 9. Optional yt-dlp paired audio auto-download & FFmpeg A/V mux (MP4 480p-1440p)
    if (!opts.paired_audio_url.empty() && !is_cancelled()) {
        emit_progress(total_bytes, "Downloading audio", result.parts, true);
        const std::string ext = opts.paired_audio_ext.empty() ? "m4a" : to_lower(opts.paired_audio_ext);
        const std::string audio_path = resolved_path + ".paired." + ext;
        std::ofstream aout(audio_path, std::ios::binary | std::ios::trunc);
        if (aout.is_open()) {
            HttpRequest areq;
            areq.download_id = opts.download_id;
            areq.method = "GET";
            areq.url = opts.paired_audio_url;
            areq.headers = opts.paired_audio_headers;
            const HttpResponse aresp = http_execute(
                areq,
                cancel_token,
                [&](const uint8_t* data, size_t len) -> bool {
                    if (is_cancelled()) return false;
                    aout.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(len));
                    return aout.good();
                }
            );
            aout.flush();
            aout.close();

            if (!is_cancelled() && aresp.error_code == 0 && aresp.status_code < 400 && file_size_bytes(audio_path) > 0) {
                emit_progress(total_bytes, "Muxing A/V", result.parts, true);
                const size_t dot = resolved_path.rfind('.');
                const std::string base = dot != std::string::npos ? resolved_path.substr(0, dot) : resolved_path;
                const std::string mux_ext = (ext == "m4a" || ext == "aac") ? "mp4" : "mkv";
                const std::string muxed_path = base + "_mux." + mux_ext;
                if (call_ffmpeg_merge_va(resolved_path, audio_path, muxed_path) && file_exists_on_disk(muxed_path)) {
                    std::filesystem::remove(resolved_path, ec);
                    output_path = muxed_path;
                }
            }
            std::filesystem::remove(audio_path, ec);
        }
    }

    result.ok = true;
    result.final_path = output_path;
    result.final_name = std::filesystem::path(output_path).filename().string();
    result.total_bytes = total_bytes > 0 ? total_bytes : std::max<int64_t>(0, file_size_bytes(output_path));
    return result;
}

} // namespace ndm::core

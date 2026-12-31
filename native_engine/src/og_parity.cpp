#include "ndm_engine.h"

#include <algorithm>
#include <array>
#include <cerrno>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <fcntl.h>
#include <mutex>
#include <regex>
#include <string>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>

namespace {

std::string trim(const std::string& s) {
    size_t a = 0;
    while (a < s.size() && std::isspace(static_cast<unsigned char>(s[a]))) ++a;
    size_t b = s.size();
    while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1]))) --b;
    return s.substr(a, b - a);
}

std::string to_lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
    });
    return s;
}

int write_cstr(const std::string& s, char* out, size_t out_len) {
    if (!out || out_len == 0) return -1;
    if (s.size() + 1 > out_len) return -2;
    std::memcpy(out, s.c_str(), s.size() + 1);
    return 0;
}

std::string extract_host(const std::string& url) {
    std::string u = trim(url);
    size_t scheme = u.find("://");
    size_t start = scheme == std::string::npos ? 0 : scheme + 3;
    size_t end = u.find_first_of("/?#", start);
    std::string auth = end == std::string::npos ? u.substr(start) : u.substr(start, end - start);
    size_t at = auth.rfind('@');
    if (at != std::string::npos) auth = auth.substr(at + 1);
    size_t colon = auth.find(':');
    if (colon != std::string::npos) auth = auth.substr(0, colon);
    return to_lower(auth);
}

std::string strip_www(const std::string& host) {
    if (host.rfind("www.", 0) == 0) return host.substr(4);
    return host;
}

bool ends_with(const std::string& s, const char* suffix) {
    size_t slen = std::strlen(suffix);
    return s.size() >= slen && s.compare(s.size() - slen, slen, suffix) == 0;
}

bool is_likely_non_ad_asset(const std::string& url) {
    std::string path = to_lower(url);
    auto hash = path.find('#');
    if (hash != std::string::npos) path = path.substr(0, hash);
    auto q = path.find('?');
    if (q != std::string::npos) path = path.substr(0, q);
    return ends_with(path, ".png") || ends_with(path, ".jpg") ||
           ends_with(path, ".jpeg") || ends_with(path, ".gif") ||
           ends_with(path, ".webp") || ends_with(path, ".css") ||
           ends_with(path, ".woff") || ends_with(path, ".woff2") ||
           ends_with(path, ".ttf") || ends_with(path, ".ico");
}

std::string url_encode(const std::string& value) {
    static constexpr char kHex[] = "0123456789ABCDEF";
    std::string out;
    out.reserve(value.size() * 3);
    for (unsigned char c : value) {
        if (std::isalnum(c) || c == '-' || c == '_' || c == '.' || c == '~') {
            out.push_back(static_cast<char>(c));
        } else if (c == ' ') {
            out.push_back('+');
        } else {
            out.push_back('%');
            out.push_back(kHex[(c >> 4) & 0xF]);
            out.push_back(kHex[c & 0xF]);
        }
    }
    return out;
}

static constexpr std::array<const char*, 15> kAlwaysBlockedHosts = {
    "doubleclick.net",
    "googlesyndication.com",
    "googleadservices.com",
    "adservice.google.com",
    "adservice.google.co.in",
    "adsystem.amazon.com",
    "adnxs.com",
    "criteo.com",
    "taboola.com",
    "outbrain.com",
    "scorecardresearch.com",
    "googletagservices.com",
    "facebook.net",
    "appsflyer.com",
    "adjust.com",
};

static constexpr std::array<const char*, 11> kAdUrlMarkers = {
    "/ads/",
    "adservice",
    "doubleclick",
    "googlesyndication",
    "googletagmanager",
    "google-analytics",
    "analytics",
    "tracking",
    "tracker",
    "pixel",
    "beacon",
};

static constexpr std::array<const char*, 11> kYtDlpHosts = {
    "youtube.com",
    "youtu.be",
    "instagram.com",
    "tiktok.com",
    "twitter.com",
    "x.com",
    "reddit.com",
    "facebook.com",
    "fb.watch",
    "vimeo.com",
    "dailymotion.com",
};

bool host_matches_domain_list(const std::string& host, const char* const* list, size_t count) {
    if (host.empty()) return false;
    std::string candidate = host;
    while (true) {
        for (size_t i = 0; i < count; ++i) {
            if (candidate == list[i]) return true;
        }
        size_t dot = candidate.find('.');
        if (dot == std::string::npos || dot + 1 >= candidate.size()) return false;
        candidate = candidate.substr(dot + 1);
    }
}

} // namespace

extern "C" {

NDM_API int32_t ndm_adblock_should_block_ex(
    const char* request_url,
    const char* page_url,
    int32_t is_main_frame
) {
    if (is_main_frame) return 0;
    if (!request_url || request_url[0] == '\0') return 0;

    std::string req_host = extract_host(request_url);
    if (req_host.empty()) return 0;
    std::string req_no_www = strip_www(req_host);

    std::string page_no_www;
    if (page_url && page_url[0] != '\0') {
        page_no_www = strip_www(extract_host(page_url));
    }

    // Never block first-party resources (matches OG AdBlocker.kt)
    if (!page_no_www.empty() && page_no_www == req_no_www) {
        return 0;
    }

    // Built-in OG alwaysBlockedHosts with parent-domain walk
    if (host_matches_domain_list(req_host, kAlwaysBlockedHosts.data(), kAlwaysBlockedHosts.size())) {
        return 1;
    }

    // Dynamic loaded filter rules in C++20 AdBlock engine
    if (ndm_adblock_should_block(request_url) == 1) {
        return 1;
    }

    // Skip likely non-ad static assets after explicit blocklists
    if (is_likely_non_ad_asset(request_url)) {
        return 0;
    }

    // Third-party URL ad/tracker markers
    if (!page_no_www.empty() && page_no_www != req_no_www) {
        std::string norm = to_lower(request_url);
        for (const char* marker : kAdUrlMarkers) {
            if (norm.find(marker) != std::string::npos) return 1;
        }
    }
    return 0;
}

NDM_API int32_t ndm_resolve_browser_input(
    const char* input,
    int32_t engine_id,
    char* out_url,
    size_t out_len
) {
    if (!input || !out_url || out_len == 0) return -1;
    std::string raw = trim(input);
    if (raw.empty()) return write_cstr("", out_url, out_len);

    std::string low = to_lower(raw);
    if (low.rfind("http://", 0) == 0 || low.rfind("https://", 0) == 0 ||
        low.rfind("file://", 0) == 0 || low.rfind("about:", 0) == 0) {
        return write_cstr(raw, out_url, out_len);
    }

    bool has_space = raw.find(' ') != std::string::npos || raw.find('\t') != std::string::npos;
    bool looks_like_host = !has_space && (
        raw.find('.') != std::string::npos ||
        low.rfind("localhost", 0) == 0
    );
    if (looks_like_host) {
        return write_cstr("https://" + raw, out_url, out_len);
    }

    std::string q = url_encode(raw);
    std::string target;
    switch (engine_id) {
        case 1: target = "https://www.google.com/search?q=" + q; break;
        case 2: target = "https://search.brave.com/search?q=" + q; break;
        case 3: target = "https://www.bing.com/search?q=" + q; break;
        case 4: target = "https://www.startpage.com/do/search?query=" + q; break;
        case 0:
        default: target = "https://duckduckgo.com/?q=" + q; break;
    }
    return write_cstr(target, out_url, out_len);
}

NDM_API int32_t ndm_extract_media_quality(
    const char* url,
    char* out_buf,
    size_t out_len
) {
    if (!url || !out_buf || out_len == 0) return -1;
    std::string u = to_lower(url);
    static const std::pair<const char*, const char*> kTags[] = {
        {"2160p", "2160p"}, {"4k", "4K"}, {"1440p", "1440p"}, {"2k", "2K"},
        {"1080p", "1080p"}, {"720p", "720p"}, {"480p", "480p"},
        {"360p", "360p"}, {"240p", "240p"}, {"144p", "144p"},
        {"320kbps", "320kbps"}, {"256kbps", "256kbps"}, {"192kbps", "192kbps"},
        {"128kbps", "128kbps"}, {"320k", "320kbps"}, {"128k", "128kbps"},
    };
    for (const auto& [needle, label] : kTags) {
        if (u.find(needle) != std::string::npos) {
            return write_cstr(label, out_buf, out_len) == 0 ? 1 : -2;
        }
    }
    return 0;
}

NDM_API int32_t ndm_validate_resume_metadata(
    const char* old_etag,
    const char* new_etag,
    const char* old_last_mod,
    const char* new_last_mod,
    int64_t old_size,
    int64_t new_size
) {
    if (old_size > 0 && new_size > 0 && old_size != new_size) {
        return 1; // size changed
    }
    if (old_etag && new_etag && old_etag[0] != '\0' && new_etag[0] != '\0') {
        if (std::strcmp(old_etag, new_etag) != 0) return 1; // ETag changed
    }
    if (old_last_mod && new_last_mod && old_last_mod[0] != '\0' && new_last_mod[0] != '\0') {
        if (std::strcmp(old_last_mod, new_last_mod) != 0) return 1; // Last-Modified changed
    }
    return 0;
}

NDM_API int64_t ndm_get_free_disk_bytes(const char* dir_path) {
    if (!dir_path || dir_path[0] == '\0') return -1;
    struct statvfs st {};
    if (::statvfs(dir_path, &st) != 0) return -1;
    return static_cast<int64_t>(st.f_bavail) * static_cast<int64_t>(st.f_frsize);
}

NDM_API int32_t ndm_check_storage_space(
    int64_t required_bytes,
    int64_t free_bytes,
    int64_t safety_margin_bytes
) {
    if (free_bytes < 0) return 1; // unknown free space -> don't block
    if (required_bytes <= 0) return 1;
    int64_t margin = safety_margin_bytes > 0 ? safety_margin_bytes : 0;
    return free_bytes >= (required_bytes + margin) ? 1 : 0;
}

NDM_API int32_t ndm_calc_retry_delay_ms(
    int32_t attempt_index,
    int32_t max_retries
) {
    if (max_retries <= 0 || attempt_index >= max_retries) return -1;
    if (attempt_index < 0) attempt_index = 0;
    int32_t shift = std::min(attempt_index, 5);
    int32_t delay = 500 * (1 << shift);
    return std::min(delay, 15000);
}

NDM_API int32_t ndm_should_fallback_to_ytdlp(
    const char* url,
    int32_t http_status,
    const char* content_type
) {
    if (!url || url[0] == '\0') return 0;
    std::string host = strip_www(extract_host(url));
    bool is_video_host = host_matches_domain_list(host, kYtDlpHosts.data(), kYtDlpHosts.size());
    std::string ct = content_type ? to_lower(content_type) : "";
    bool is_html = ct.find("text/html") != std::string::npos;

    if (is_video_host && (is_html || http_status == 403 || http_status == 404 || http_status == 429 || http_status == 200)) {
        return 1;
    }
    if (is_html && (http_status == 200 || http_status == 403)) {
        return 0; // non-video HTML page should not blindly spawn yt-dlp unless video host
    }
    return 0;
}

NDM_API int32_t ndm_preallocate_file(
    const char* file_path,
    int64_t size_bytes
) {
    if (!file_path || size_bytes < 0) return -1;
    int fd = ::open(file_path, O_CREAT | O_RDWR, 0644);
    if (fd < 0) return -2;
    int rc = 0;
    if (size_bytes > 0) {
#if defined(__linux__) || defined(__ANDROID__)
        rc = ::posix_fallocate(fd, 0, static_cast<off_t>(size_bytes));
        if (rc != 0) {
            rc = ::ftruncate(fd, static_cast<off_t>(size_bytes)) == 0 ? 0 : -3;
        }
#else
        rc = ::ftruncate(fd, static_cast<off_t>(size_bytes)) == 0 ? 0 : -3;
#endif
    }
    ::close(fd);
    return rc == 0 ? 0 : -3;
}

NDM_API int32_t ndm_atomic_write_file(
    const char* dest_path,
    const uint8_t* content,
    size_t content_len
) {
    if (!dest_path || (!content && content_len > 0)) return -1;
    static std::mutex write_mutex;
    std::lock_guard<std::mutex> lock(write_mutex);
    std::string tmp_path = std::string(dest_path) + ".tmp";
    int fd = ::open(tmp_path.c_str(), O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (fd < 0) return -2;

    size_t written = 0;
    while (written < content_len) {
        ssize_t n = ::write(fd, content + written, content_len - written);
        if (n <= 0) {
            ::close(fd);
            ::unlink(tmp_path.c_str());
            return -3;
        }
        written += static_cast<size_t>(n);
    }
    ::fsync(fd);
    ::close(fd);
    if (::rename(tmp_path.c_str(), dest_path) != 0) {
        ::unlink(tmp_path.c_str());
        return -4;
    }
    return 0;
}

NDM_API int64_t ndm_read_file(
    const char* file_path,
    uint8_t* out_content,
    size_t out_capacity
) {
    if (!file_path || file_path[0] == '\0') return -1;

    std::ifstream in(file_path, std::ios::binary | std::ios::ate);
    if (!in.is_open()) return -2;
    const std::streamoff size = in.tellg();
    constexpr std::streamoff kMaxReadBytes = 64LL * 1024LL * 1024LL;
    if (size < 0 || size > kMaxReadBytes) return -3;
    if (!out_content && out_capacity == 0) return static_cast<int64_t>(size);
    if (!out_content || static_cast<uint64_t>(size) > out_capacity) return -4;

    in.seekg(0, std::ios::beg);
    if (size > 0) {
        in.read(reinterpret_cast<char*>(out_content), static_cast<std::streamsize>(size));
        if (!in || in.gcount() != size) return -5;
    }
    return static_cast<int64_t>(size);
}

NDM_API int32_t ndm_append_file(
    const char* file_path,
    const uint8_t* content,
    size_t content_len
) {
    if (!file_path || file_path[0] == '\0' || (!content && content_len > 0)) return -1;
    const int fd = ::open(file_path, O_CREAT | O_WRONLY | O_APPEND, 0644);
    if (fd < 0) return -2;
    size_t written = 0;
    while (written < content_len) {
        const ssize_t count = ::write(fd, content + written, content_len - written);
        if (count <= 0) {
            ::close(fd);
            return -3;
        }
        written += static_cast<size_t>(count);
    }
    const bool flushed = ::fsync(fd) == 0;
    ::close(fd);
    return flushed ? 0 : -4;
}

NDM_API int32_t ndm_delete_file(const char* file_path) {
    if (!file_path || file_path[0] == '\0') return -1;
    if (::unlink(file_path) == 0 || errno == ENOENT) return 0;
    return -2;
}

NDM_API int32_t ndm_file_exists_on_disk(const char* file_path) {
    if (!file_path || file_path[0] == '\0') return 0;
    struct stat st {};
    if (::stat(file_path, &st) != 0) return 0;
    return S_ISREG(st.st_mode) ? 1 : 0;
}

NDM_API int32_t ndm_should_keep_alive_service(
    int32_t active_downloads,
    int32_t merging_count,
    int32_t ytdlp_extracting
) {
    return (active_downloads > 0 || merging_count > 0 || ytdlp_extracting > 0) ? 1 : 0;
}

NDM_API int32_t ndm_favicon_url_for_page(
    const char* page_url,
    char* out_url,
    size_t out_len
) {
    if (!page_url || !out_url || out_len == 0) return -1;
    std::string u = trim(page_url);
    size_t scheme = u.find("://");
    if (scheme == std::string::npos) return -2;
    size_t slash = u.find('/', scheme + 3);
    std::string origin = slash == std::string::npos ? u : u.substr(0, slash);
    return write_cstr(origin + "/favicon.ico", out_url, out_len);
}

} // extern "C"

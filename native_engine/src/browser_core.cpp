#include "ndm_core.hpp"

#include <algorithm>
#include <array>
#include <cstring>
#include <mutex>
#include <sstream>
#include <string>
#include <unordered_set>
#include <vector>

namespace ndm::core {

namespace {

std::mutex g_adblock_mutex;
std::unordered_set<std::string> g_blocked_hosts;
std::unordered_set<std::string> g_allowed_hosts;
std::vector<std::string> g_blocked_substrings;
std::vector<std::string> g_allowed_substrings;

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

bool ends_with(const std::string& s, const char* suffix) {
    const size_t n = std::strlen(suffix);
    return s.size() >= n && s.compare(s.size() - n, n, suffix) == 0;
}

bool host_in_set_or_parent(const std::string& host, const std::unordered_set<std::string>& set) {
    if (host.empty() || set.empty()) return false;
    std::string candidate = host;
    while (true) {
        if (set.find(candidate) != set.end()) return true;
        const size_t dot = candidate.find('.');
        if (dot == std::string::npos || dot + 1 >= candidate.size()) return false;
        candidate = candidate.substr(dot + 1);
    }
}

bool host_in_array_or_parent(const std::string& host, const char* const* list, size_t count) {
    if (host.empty()) return false;
    std::string candidate = host;
    while (true) {
        for (size_t i = 0; i < count; ++i) {
            if (candidate == list[i]) return true;
        }
        const size_t dot = candidate.find('.');
        if (dot == std::string::npos || dot + 1 >= candidate.size()) return false;
        candidate = candidate.substr(dot + 1);
    }
}

bool is_non_ad_static_asset(const std::string& url) {
    std::string path = to_lower(url);
    const size_t hash = path.find('#');
    if (hash != std::string::npos) path = path.substr(0, hash);
    const size_t q = path.find('?');
    if (q != std::string::npos) path = path.substr(0, q);
    return ends_with(path, ".png") || ends_with(path, ".jpg") ||
           ends_with(path, ".jpeg") || ends_with(path, ".gif") ||
           ends_with(path, ".webp") || ends_with(path, ".css") ||
           ends_with(path, ".woff") || ends_with(path, ".woff2") ||
           ends_with(path, ".ttf") || ends_with(path, ".ico");
}

int32_t ingest_rules_locked(const std::string& rules_text) {
    std::istringstream iss(rules_text);
    std::string raw;
    int32_t added = 0;
    while (std::getline(iss, raw)) {
        std::string line = trim(raw);
        if (line.empty()) continue;
        // Skip comments and cosmetic rules
        if (line.front() == '!' || line.front() == '#' || line.front() == '[') continue;
        if (line.find("##") != std::string::npos || line.find("#@#") != std::string::npos) continue;

        bool is_allow = false;
        if (line.rfind("@@", 0) == 0) {
            is_allow = true;
            line = line.substr(2);
        }

        // Strip option modifiers ($script,third-party,...)
        const size_t dollar = line.find('$');
        if (dollar != std::string::npos) line = trim(line.substr(0, dollar));
        if (line.empty()) continue;

        // Hosts file format: "0.0.0.0 domain.com" or "127.0.0.1 domain.com"
        if (line.rfind("0.0.0.0 ", 0) == 0 || line.rfind("127.0.0.1 ", 0) == 0) {
            std::istringstream hs(line);
            std::string ip, host;
            hs >> ip >> host;
            host = to_lower(trim(host));
            if (!host.empty() && host != "localhost" && host != "0.0.0.0") {
                g_blocked_hosts.insert(host);
                ++added;
            }
            continue;
        }

        // AdBlock domain anchor format: ||domain.com^
        if (line.rfind("||", 0) == 0) {
            std::string rule = line.substr(2);
            const size_t end = rule.find_first_of("^/");
            if (end == std::string::npos || rule[end] == '^') {
                const std::string host = to_lower(trim(end == std::string::npos ? rule : rule.substr(0, end)));
                if (!host.empty()) {
                    if (is_allow) g_allowed_hosts.insert(host);
                    else g_blocked_hosts.insert(host);
                    ++added;
                    continue;
                }
            }
            const std::string sub = to_lower(rule);
            if (is_allow) g_allowed_substrings.push_back(sub);
            else g_blocked_substrings.push_back(sub);
            ++added;
            continue;
        }

        // Plain domain or URL substring
        const std::string low = to_lower(line);
        if (low.find('/') == std::string::npos && low.find('*') == std::string::npos && low.find('.') != std::string::npos) {
            if (is_allow) g_allowed_hosts.insert(low);
            else g_blocked_hosts.insert(low);
        } else {
            if (is_allow) g_allowed_substrings.push_back(low);
            else g_blocked_substrings.push_back(low);
        }
        ++added;
    }
    return added;
}

std::string url_title_fallback(const std::string& url) {
    std::string clean = url;
    const size_t q = clean.find_first_of("?#");
    if (q != std::string::npos) clean = clean.substr(0, q);
    const size_t slash = clean.rfind('/');
    if (slash == std::string::npos || slash + 1 >= clean.size()) return "media";
    return sanitize_filename(percent_decode(clean.substr(slash + 1)));
}

} // namespace

void adblock_clear_rules() {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    g_blocked_hosts.clear();
    g_allowed_hosts.clear();
    g_blocked_substrings.clear();
    g_allowed_substrings.clear();
}

int32_t adblock_load_rules(const std::string& rules_text) {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    g_blocked_hosts.clear();
    g_allowed_hosts.clear();
    g_blocked_substrings.clear();
    g_allowed_substrings.clear();
    return ingest_rules_locked(rules_text);
}

int32_t adblock_append_rules(const std::string& rules_text) {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    return ingest_rules_locked(rules_text);
}

int32_t adblock_rule_count() {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    return static_cast<int32_t>(
        g_blocked_hosts.size() + g_allowed_hosts.size() +
        g_blocked_substrings.size() + g_allowed_substrings.size());
}

bool adblock_should_block(const std::string& url) {
    if (url.empty()) return false;
    const std::string host = extract_host(url);
    const std::string low = to_lower(url);
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    if (host_in_set_or_parent(host, g_allowed_hosts)) return false;
    for (const auto& s : g_allowed_substrings) {
        if (low.find(s) != std::string::npos) return false;
    }
    if (host_in_set_or_parent(host, g_blocked_hosts)) return true;
    for (const auto& s : g_blocked_substrings) {
        if (low.find(s) != std::string::npos) return true;
    }
    return false;
}

bool adblock_should_block_ex(const std::string& request_url, const std::string& page_url, bool is_main_frame) {
    if (is_main_frame || request_url.empty()) return false;
    const std::string req_host = extract_host(request_url);
    if (req_host.empty()) return false;
    const std::string req_no_www = strip_www(req_host);
    const std::string page_no_www = page_url.empty() ? "" : strip_www(extract_host(page_url));

    // Never block first-party resources or subdomains (OG AdBlocker.kt parity)
    if (!page_no_www.empty() &&
        (req_no_www == page_no_www ||
         (req_no_www.size() > page_no_www.size() + 1 &&
          req_no_www[req_no_www.size() - page_no_www.size() - 1] == '.' &&
          req_no_www.compare(req_no_www.size() - page_no_www.size(), page_no_www.size(), page_no_www) == 0))) {
        return false;
    }

    // Explicit allowlist (@@||...^) overrides built-in always-blocked hosts
    {
        const std::string low = to_lower(request_url);
        std::lock_guard<std::mutex> lock(g_adblock_mutex);
        if (host_in_set_or_parent(req_host, g_allowed_hosts)) return false;
        for (const auto& s : g_allowed_substrings) {
            if (low.find(s) != std::string::npos) return false;
        }
    }

    if (host_in_array_or_parent(req_host, kAlwaysBlockedHosts.data(), kAlwaysBlockedHosts.size())) {
        return true;
    }
    if (adblock_should_block(request_url)) return true;
    if (is_non_ad_static_asset(request_url)) return false;

    if (!page_no_www.empty() && page_no_www != req_no_www) {
        const std::string norm = to_lower(request_url);
        for (const char* marker : kAdUrlMarkers) {
            if (norm.find(marker) != std::string::npos) return true;
        }
    }
    return false;
}

std::string resolve_browser_input(const std::string& input, int32_t engine_id) {
    const std::string raw = trim(input);
    if (raw.empty()) return "";
    const std::string low = to_lower(raw);
    if (low.rfind("http://", 0) == 0 || low.rfind("https://", 0) == 0 ||
        low.rfind("file://", 0) == 0 || low.rfind("about:", 0) == 0) {
        return raw;
    }
    const bool has_space = raw.find(' ') != std::string::npos || raw.find('\t') != std::string::npos;
    if (!has_space && (raw.find('.') != std::string::npos || low.rfind("localhost", 0) == 0)) {
        return "https://" + raw;
    }
    const std::string q = url_encode(raw);
    switch (engine_id) {
        case 1: return "https://www.google.com/search?q=" + q;
        case 2: return "https://search.brave.com/search?q=" + q;
        case 3: return "https://www.bing.com/search?q=" + q;
        case 4: return "https://www.startpage.com/do/search?query=" + q;
        case 0:
        default: return "https://duckduckgo.com/?q=" + q;
    }
}

bool classify_media_url(const std::string& url, ClassifiedMedia& out) {
    out = ClassifiedMedia{};
    if (!is_valid_url(url)) return false;
    std::string clean = to_lower(url);
    const size_t hash = clean.find('#');
    if (hash != std::string::npos) clean = clean.substr(0, hash);
    const size_t q = clean.find('?');
    const std::string path = q == std::string::npos ? clean : clean.substr(0, q);

    if (ends_with(path, ".m3u8") || clean.find(".m3u8?") != std::string::npos) {
        out = {"Streams", "HLS", url_title_fallback(url), true, true, true};
        return true;
    }
    if (ends_with(path, ".mpd") || clean.find(".mpd?") != std::string::npos) {
        out = {"Streams", "DASH", url_title_fallback(url), true, true, true};
        return true;
    }
    if (ends_with(path, ".mp4") || ends_with(path, ".m4v") || clean.find(".mp4?") != std::string::npos) {
        out = {"Video", "MP4", url_title_fallback(url), true, true, false};
        return true;
    }
    if (ends_with(path, ".mkv")) { out = {"Video", "MKV", url_title_fallback(url), true, true, false}; return true; }
    if (ends_with(path, ".webm")) { out = {"Video", "WEBM", url_title_fallback(url), true, true, false}; return true; }
    if (ends_with(path, ".mov")) { out = {"Video", "MOV", url_title_fallback(url), true, true, false}; return true; }
    if (ends_with(path, ".ts")) { out = {"Video", "TS", url_title_fallback(url), true, true, false}; return true; }
    if (ends_with(path, ".m4a")) { out = {"Audio", "M4A", url_title_fallback(url), false, true, false}; return true; }
    if (ends_with(path, ".mp3")) { out = {"Audio", "MP3", url_title_fallback(url), false, true, false}; return true; }
    if (ends_with(path, ".aac")) { out = {"Audio", "AAC", url_title_fallback(url), false, true, false}; return true; }
    if (ends_with(path, ".flac")) { out = {"Audio", "FLAC", url_title_fallback(url), false, true, false}; return true; }
    if (ends_with(path, ".ogg") || ends_with(path, ".opus")) {
        out = {"Audio", ends_with(path, ".opus") ? "OPUS" : "OGG", url_title_fallback(url), false, true, false};
        return true;
    }
    if (ends_with(path, ".zip")) { out = {"Files", "ZIP", url_title_fallback(url), false, false, false}; return true; }
    if (ends_with(path, ".rar")) { out = {"Files", "RAR", url_title_fallback(url), false, false, false}; return true; }
    if (ends_with(path, ".7z")) { out = {"Files", "7Z", url_title_fallback(url), false, false, false}; return true; }
    if (ends_with(path, ".apk")) { out = {"Files", "APK", url_title_fallback(url), false, false, false}; return true; }
    if (ends_with(path, ".pdf")) { out = {"Files", "PDF", url_title_fallback(url), false, false, false}; return true; }
    return false;
}

bool extract_media_quality(const std::string& url, std::string& out_label) {
    const std::string u = to_lower(url);
    static constexpr std::pair<const char*, const char*> kTags[] = {
        {"2160p", "2160p"}, {"4k", "4K"}, {"1440p", "1440p"}, {"2k", "2K"},
        {"1080p", "1080p"}, {"720p", "720p"}, {"480p", "480p"},
        {"360p", "360p"}, {"240p", "240p"}, {"144p", "144p"},
        {"320kbps", "320kbps"}, {"256kbps", "256kbps"}, {"192kbps", "192kbps"},
        {"128kbps", "128kbps"}, {"320k", "320kbps"}, {"128k", "128kbps"},
    };
    for (const auto& [needle, label] : kTags) {
        if (u.find(needle) != std::string::npos) {
            out_label = label;
            return true;
        }
    }
    return false;
}

std::string favicon_url_for_page(const std::string& page_url) {
    const std::string u = trim(page_url);
    const size_t scheme = u.find("://");
    if (scheme == std::string::npos) return "";
    const size_t slash = u.find('/', scheme + 3);
    const std::string origin = slash == std::string::npos ? u : u.substr(0, slash);
    return origin + "/favicon.ico";
}

bool should_fallback_to_ytdlp(const std::string& url, int32_t http_status, const std::string& content_type) {
    if (url.empty()) return false;
    const std::string host = strip_www(extract_host(url));
    const bool is_video_host = host_in_array_or_parent(host, kYtDlpHosts.data(), kYtDlpHosts.size());
    const std::string ct = to_lower(content_type);
    const bool is_html = ct.find("text/html") != std::string::npos;
    if (is_video_host && (is_html || http_status == 200 || http_status == 403 || http_status == 404 || http_status == 429)) {
        return true;
    }
    return false;
}

} // namespace ndm::core

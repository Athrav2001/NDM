#include "ndm_engine.h"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <iomanip>
#include <mutex>
#include <sstream>
#include <string>
#include <unordered_set>
#include <vector>

namespace ndm::crypto {
int32_t hash_file(const std::string& path, const std::string& algorithm, std::string& out_hex);
}
namespace ndm::hls {
int parse_playlist(const std::string& text, const std::string& base_url, std::string& out);
}

namespace {

std::mutex g_adblock_mutex;
std::unordered_set<std::string> g_block_domains;
std::unordered_set<std::string> g_allow_domains;
std::vector<std::string> g_block_substrings;
std::vector<std::string> g_allow_substrings;

std::string to_lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
    });
    return s;
}

std::string to_upper(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::toupper(c));
    });
    return s;
}

std::string trim(const std::string& s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) ++start;
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) --end;
    return s.substr(start, end - start);
}

int32_t copy_out(const std::string& src, char* dst, size_t dst_len) {
    if (!dst || dst_len == 0) return -1;
    size_t n = std::min(src.size(), dst_len - 1);
    std::memcpy(dst, src.data(), n);
    dst[n] = '\0';
    return 0;
}

std::string extract_host(const std::string& raw_url) {
    std::string u = to_lower(raw_url);
    auto pos = u.find("://");
    if (pos != std::string::npos) u = u.substr(pos + 3);
    auto at = u.find('@');
    auto slash = u.find_first_of("/?#");
    if (at != std::string::npos && (slash == std::string::npos || at < slash)) {
        u = u.substr(at + 1);
    }
    auto end = u.find_first_of("/?#:");
    if (end != std::string::npos) u = u.substr(0, end);
    return u;
}

bool wildcard_match_ci(const std::string& text, const std::string& pattern) {
    std::string t = to_lower(text);
    std::string p = to_lower(pattern);
    size_t ti = 0, pi = 0, star = std::string::npos, match = 0;
    while (ti < t.size()) {
        if (pi < p.size() && (p[pi] == '?' || p[pi] == t[ti])) {
            ++ti;
            ++pi;
        } else if (pi < p.size() && p[pi] == '*') {
            star = pi++;
            match = ti;
        } else if (star != std::string::npos) {
            pi = star + 1;
            ti = ++match;
        } else {
            return false;
        }
    }
    while (pi < p.size() && p[pi] == '*') ++pi;
    return pi == p.size();
}

bool domain_matches_set(const std::string& host, const std::unordered_set<std::string>& set) {
    if (host.empty() || set.empty()) return false;
    std::string cur = host;
    while (true) {
        if (set.count(cur) > 0) return true;
        auto dot = cur.find('.');
        if (dot == std::string::npos) break;
        cur = cur.substr(dot + 1);
    }
    return false;
}

void append_rules_locked(const char* rules_text) {
    if (!rules_text) return;
    std::istringstream iss(rules_text);
    std::string line;
    while (std::getline(iss, line)) {
        std::string t = trim(line);
        if (t.empty() || t[0] == '!' || t[0] == '#' || t[0] == '[') continue;
        // Skip cosmetic/element-hiding rules
        if (t.find("##") != std::string::npos ||
            t.find("#@#") != std::string::npos ||
            t.find("#?#") != std::string::npos) {
            continue;
        }

        bool is_allow = false;
        if (t.rfind("@@", 0) == 0) {
            is_allow = true;
            t = t.substr(2);
        }

        // Strip trailing $options (simple network matching)
        auto dollar = t.find('$');
        if (dollar != std::string::npos) {
            t = t.substr(0, dollar);
        }
        t = to_lower(trim(t));
        if (t.empty()) continue;

        if (t.rfind("||", 0) == 0) {
            t = t.substr(2);
            auto end = t.find_first_of("^/*");
            if (end != std::string::npos) t = t.substr(0, end);
            if (!t.empty() && t.find('.') != std::string::npos) {
                (is_allow ? g_allow_domains : g_block_domains).insert(t);
            }
            continue;
        }
        if (!is_allow && (t.rfind("0.0.0.0 ", 0) == 0 || t.rfind("127.0.0.1 ", 0) == 0)) {
            auto sp = t.find(' ');
            if (sp != std::string::npos) {
                std::string host = trim(t.substr(sp + 1));
                auto hash = host.find('#');
                if (hash != std::string::npos) host = trim(host.substr(0, hash));
                if (!host.empty() && host != "localhost" && host != "0.0.0.0") {
                    g_block_domains.insert(host);
                }
            }
            continue;
        }
        if (t.size() >= 4) {
            (is_allow ? g_allow_substrings : g_block_substrings).push_back(t);
        }
    }
}

bool ends_with(const std::string& s, const std::string& suffix) {
    return s.size() >= suffix.size() &&
           s.compare(s.size() - suffix.size(), suffix.size(), suffix) == 0;
}

} // namespace

extern "C" {

NDM_API const char* ndm_engine_version(void) {
    return "NDM-C++20-2.1.0";
}

NDM_API int32_t ndm_verify_file_checksum(
    const char* file_path,
    const char* algorithm,
    char* out_hex,
    size_t out_len
) {
    if (!file_path || !algorithm || !out_hex || out_len == 0) return -1;
    std::string hex;
    int32_t rc = ndm::crypto::hash_file(file_path, algorithm, hex);
    if (rc != 0) return rc;
    if (hex.size() + 1 > out_len) return -4;
    return copy_out(hex, out_hex, out_len);
}

NDM_API int32_t ndm_expand_batch_wildcard(
    const char* template_url,
    int32_t from_val,
    int32_t to_val,
    int32_t len_mode,
    int32_t custom_len,
    char* out_buf,
    size_t out_len
) {
    if (!template_url || !out_buf || out_len == 0) return -1;
    std::string tmpl(template_url);
    if (tmpl.empty()) return -1;

    int32_t count = std::abs(to_val - from_val) + 1;
    if (count < 1 || count > 1000) return -2;

    if (tmpl.find('*') == std::string::npos) {
        if (copy_out(tmpl, out_buf, out_len) != 0) return -3;
        return 1;
    }

    int32_t step = (to_val >= from_val) ? 1 : -1;
    int32_t width = 0;
    if (len_mode == 0) {
        width = static_cast<int32_t>(std::to_string(std::max(std::abs(from_val), std::abs(to_val))).size());
    } else if (len_mode == 2) {
        width = std::clamp(custom_len, 1, 10);
    }

    std::string result;
    result.reserve(static_cast<size_t>(count) * (tmpl.size() + 8));

    for (int32_t i = 0; i < count; ++i) {
        int32_t val = from_val + i * step;
        std::ostringstream oss;
        if (width > 0) {
            oss << std::setw(width) << std::setfill('0') << val;
        } else {
            oss << val;
        }
        std::string num = oss.str();
        std::string line = tmpl;
        size_t pos = 0;
        while ((pos = line.find('*', pos)) != std::string::npos) {
            line.replace(pos, 1, num);
            pos += num.size();
        }
        if (i > 0) result.push_back('\n');
        result += line;
    }

    if (result.size() + 1 > out_len) return -4;
    copy_out(result, out_buf, out_len);
    return count;
}

NDM_API int32_t ndm_resolve_duplicate_path(
    const char* target_dir,
    const char* filename,
    int32_t strategy,
    char* out_path,
    size_t out_len
) {
    if (!target_dir || !filename || !out_path || out_len == 0) return -1;
    namespace fs = std::filesystem;
    fs::path dir(target_dir);
    fs::path name(filename);
    fs::path full = dir / name;

    std::error_code ec;
    if (!fs::exists(full, ec) || strategy == 1) {
        return copy_out(full.string(), out_path, out_len);
    }
    if (strategy == 2) {
        return 1; // Abort
    }

    std::string stem = name.stem().string();
    std::string ext = name.extension().string();
    for (int i = 1; i <= 9999; ++i) {
        fs::path candidate = dir / (stem + " (" + std::to_string(i) + ")" + ext);
        if (!fs::exists(candidate, ec)) {
            return copy_out(candidate.string(), out_path, out_len);
        }
    }
    return -2;
}

NDM_API int32_t ndm_wildcard_match(const char* text, const char* pattern) {
    if (!text || !pattern) return 0;
    return wildcard_match_ci(text, pattern) ? 1 : 0;
}

NDM_API int32_t ndm_match_category_ext(
    const char* filename,
    const char* url,
    const char* ext_map_lines,
    char* out_name,
    size_t out_len
) {
    if (!filename || !ext_map_lines || !out_name || out_len == 0) return -1;
    std::string fname = to_lower(filename);
    std::string ext;
    auto dot = fname.rfind('.');
    if (dot != std::string::npos && dot + 1 < fname.size()) {
        ext = fname.substr(dot + 1);
    }
    std::string u = url ? to_lower(url) : "";

    std::istringstream iss(ext_map_lines);
    std::string line;
    while (std::getline(iss, line)) {
        auto sep = line.find('=');
        if (sep == std::string::npos) continue;
        std::string cat = trim(line.substr(0, sep));
        std::string exts = to_lower(line.substr(sep + 1));
        std::istringstream ess(exts);
        std::string token;
        while (ess >> token) {
            if (!ext.empty() && token == ext) {
                copy_out(cat, out_name, out_len);
                return 1;
            }
            if (!u.empty() && (token.find('*') != std::string::npos || token.find('/') != std::string::npos)) {
                std::string pat = (token.front() == '*' ? "" : "*") + token + (token.back() == '*' ? "" : "*");
                if (wildcard_match_ci(u, pat)) {
                    copy_out(cat, out_name, out_len);
                    return 1;
                }
            }
        }
    }
    return 0;
}

NDM_API int32_t ndm_classify_media_url(
    const char* url,
    char* out_buf,
    size_t out_len
) {
    if (!url || !out_buf || out_len == 0) return -1;
    std::string raw(url);
    std::string lower = to_lower(raw);
    if (lower.rfind("http://", 0) != 0 && lower.rfind("https://", 0) != 0) return 0;

    // Strip query & fragment for extension detection
    std::string path = raw;
    auto q = path.find_first_of("?#");
    if (q != std::string::npos) path = path.substr(0, q);
    std::string lpath = to_lower(path);

    // Reject common tracker/ad/tiny static assets
    static const char* kNoise[] = {
        ".js", ".css", ".png", ".jpg", ".jpeg", ".gif", ".webp",
        ".svg", ".ico", ".woff", ".woff2", ".ttf", ".json", ".xml", ".txt", ".html", ".htm"
    };
    for (const char* n : kNoise) {
        if (ends_with(lpath, n)) return 0;
    }
    if (lower.find("doubleclick") != std::string::npos ||
        lower.find("googlesyndication") != std::string::npos ||
        lower.find("/pixel") != std::string::npos ||
        lower.find("analytics") != std::string::npos) {
        return 0;
    }

    auto slash = path.rfind('/');
    std::string name = (slash != std::string::npos && slash + 1 < path.size())
        ? path.substr(slash + 1)
        : "media_file";
    std::replace(name.begin(), name.end(), '\t', ' ');

    auto dot = lpath.rfind('.');
    std::string ext = (dot != std::string::npos && dot + 1 < lpath.size())
        ? lpath.substr(dot + 1)
        : "";

    std::string group;
    std::string format = to_upper(ext);
    int has_v = 0, has_a = 0, auto_merge = 0;

    if (ext == "m3u8" || ext == "mpd") {
        group = "Streams";
        format = (ext == "m3u8") ? "HLS" : "DASH";
        has_v = 1; has_a = 1; auto_merge = 1;
    } else if (ext == "mp4" || ext == "mkv" || ext == "webm" || ext == "mov" || ext == "avi" || ext == "flv" || ext == "m4v") {
        group = "Video";
        has_v = 1; has_a = 1;
        if (lower.find("videoplayback") != std::string::npos && lower.find("mime=video") != std::string::npos) {
            has_a = 0;
        }
    } else if (ext == "mp3" || ext == "m4a" || ext == "aac" || ext == "flac" || ext == "wav" || ext == "ogg" || ext == "opus") {
        group = "Audio";
        has_v = 0; has_a = 1;
    } else if (ext == "zip" || ext == "rar" || ext == "7z" || ext == "tar" || ext == "gz" ||
               ext == "apk" || ext == "xapk" || ext == "pdf" || ext == "epub" ||
               ext == "docx" || ext == "xlsx" || ext == "pptx" || ext == "iso" || ext == "exe" || ext == "bin") {
        group = "Files";
    } else if (lower.find("mime=video") != std::string::npos) {
        group = "Video"; format = "MP4"; has_v = 1; has_a = 1;
    } else if (lower.find("mime=audio") != std::string::npos) {
        group = "Audio"; format = "M4A"; has_v = 0; has_a = 1;
    } else {
        return 0;
    }

    std::string out = group + "\t" + format + "\t" + name + "\t" +
                      std::to_string(has_v) + "\t" + std::to_string(has_a) + "\t" +
                      std::to_string(auto_merge);
    if (out.size() + 1 > out_len) return -2;
    copy_out(out, out_buf, out_len);
    return 1;
}

NDM_API int32_t ndm_parse_hls_playlist(
    const char* playlist_text,
    const char* base_url,
    char* out_buf,
    size_t out_len
) {
    if (!playlist_text || !base_url || !out_buf || out_len == 0) return -1;
    std::string out;
    int rc = ndm::hls::parse_playlist(playlist_text, base_url, out);
    if (rc != 0) return rc;
    if (out.size() + 1 > out_len) return -4;
    return copy_out(out, out_buf, out_len);
}

NDM_API void ndm_adblock_clear_rules(void) {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    g_block_domains.clear();
    g_allow_domains.clear();
    g_block_substrings.clear();
    g_allow_substrings.clear();
}

NDM_API int32_t ndm_adblock_load_rules(const char* rules_text) {
    if (!rules_text) return -1;
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    g_block_domains.clear();
    g_allow_domains.clear();
    g_block_substrings.clear();
    g_allow_substrings.clear();
    append_rules_locked(rules_text);
    return static_cast<int32_t>(
        g_block_domains.size() + g_block_substrings.size() +
        g_allow_domains.size() + g_allow_substrings.size()
    );
}

NDM_API int32_t ndm_adblock_append_rules(const char* rules_text) {
    if (!rules_text) return -1;
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    append_rules_locked(rules_text);
    return static_cast<int32_t>(
        g_block_domains.size() + g_block_substrings.size() +
        g_allow_domains.size() + g_allow_substrings.size()
    );
}

NDM_API int32_t ndm_adblock_rule_count(void) {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    return static_cast<int32_t>(
        g_block_domains.size() + g_block_substrings.size() +
        g_allow_domains.size() + g_allow_substrings.size()
    );
}

NDM_API int32_t ndm_adblock_should_block(const char* url) {
    if (!url) return 0;
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    if (g_block_domains.empty() && g_block_substrings.empty()) return 0;

    std::string host = extract_host(url);
    std::string lower_url = to_lower(url);

    // Whitelist (@@) overrides blocks
    if (domain_matches_set(host, g_allow_domains)) return 0;
    for (const auto& sub : g_allow_substrings) {
        if (lower_url.find(sub) != std::string::npos) return 0;
    }

    if (domain_matches_set(host, g_block_domains)) return 1;
    for (const auto& sub : g_block_substrings) {
        if (lower_url.find(sub) != std::string::npos) return 1;
    }
    return 0;
}

} // extern "C"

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

namespace {

std::mutex g_adblock_mutex;
std::unordered_set<std::string> g_adblock_domains;
std::vector<std::string> g_adblock_substrings;

std::string to_lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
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
    auto slash = u.find_first_of("/?#:");
    if (slash != std::string::npos) u = u.substr(0, slash);
    return u;
}

} // namespace

extern "C" {

NDM_API const char* ndm_engine_version(void) {
    return "NDM-C++20-2.0.0";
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

    // Strategy 0: AddNumbered -> file (1).ext, file (2).ext, ...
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
            if (token.size() > 2 && token[0] == '*' && !u.empty() && u.find(token.substr(1)) != std::string::npos) {
                copy_out(cat, out_name, out_len);
                return 1;
            }
        }
    }
    return 0;
}

NDM_API int32_t ndm_adblock_load_rules(const char* rules_text) {
    if (!rules_text) return -1;
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    g_adblock_domains.clear();
    g_adblock_substrings.clear();

    std::istringstream iss(rules_text);
    std::string line;
    while (std::getline(iss, line)) {
        std::string t = trim(line);
        if (t.empty() || t[0] == '!' || t[0] == '#') continue;
        t = to_lower(t);

        // Parse simple ABP ||domain^ or hosts "0.0.0.0 domain"
        if (t.rfind("||", 0) == 0) {
            t = t.substr(2);
            auto end = t.find_first_of("^/*");
            if (end != std::string::npos) t = t.substr(0, end);
            if (!t.empty()) g_adblock_domains.insert(t);
            continue;
        }
        if (t.rfind("0.0.0.0 ", 0) == 0 || t.rfind("127.0.0.1 ", 0) == 0) {
            auto sp = t.find(' ');
            if (sp != std::string::npos) {
                std::string host = trim(t.substr(sp + 1));
                if (!host.empty() && host != "localhost") {
                    g_adblock_domains.insert(host);
                }
            }
            continue;
        }
        g_adblock_substrings.push_back(t);
    }
    return static_cast<int32_t>(g_adblock_domains.size() + g_adblock_substrings.size());
}

NDM_API int32_t ndm_adblock_rule_count(void) {
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    return static_cast<int32_t>(g_adblock_domains.size() + g_adblock_substrings.size());
}

NDM_API int32_t ndm_adblock_should_block(const char* url) {
    if (!url) return 0;
    std::lock_guard<std::mutex> lock(g_adblock_mutex);
    if (g_adblock_domains.empty() && g_adblock_substrings.empty()) return 0;

    std::string host = extract_host(url);
    if (!host.empty()) {
        std::string cur = host;
        while (true) {
            if (g_adblock_domains.count(cur) > 0) return 1;
            auto dot = cur.find('.');
            if (dot == std::string::npos) break;
            cur = cur.substr(dot + 1);
        }
    }

    std::string lower_url = to_lower(url);
    for (const auto& sub : g_adblock_substrings) {
        if (lower_url.find(sub) != std::string::npos) return 1;
    }
    return 0;
}

} // extern "C"

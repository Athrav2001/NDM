#include "ndm_engine.h"

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <regex>
#include <sstream>
#include <string>
#include <unordered_set>
#include <vector>
#include <ctime>

namespace {

constexpr int64_t kSafeZoneSize = 128LL * 8192LL; // 1 MiB (matches OG PartSplitSupport.SAFE_ZONE_SIZE)
constexpr size_t kSystemMaxFileBytes = 255;       // Linux/Android NAME_MAX UTF-8 byte limit
constexpr size_t kMergeBufferSize = 256 * 1024;   // 256 KiB native merge buffer

std::string trim(const std::string& s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) {
        ++start;
    }
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) {
        --end;
    }
    return s.substr(start, end - start);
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

int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

std::string percent_decode(const std::string& in) {
    std::string out;
    out.reserve(in.size());
    for (size_t i = 0; i < in.size(); ++i) {
        if (in[i] == '%' && i + 2 < in.size()) {
            int hi = hex_val(in[i + 1]);
            int lo = hex_val(in[i + 2]);
            if (hi >= 0 && lo >= 0) {
                out.push_back(static_cast<char>((hi << 4) | lo));
                i += 2;
                continue;
            }
        }
        out.push_back(in[i]);
    }
    return out;
}

// UTF-8 safe truncation at codepoint boundary (matches OG IncompleteFileUtil.truncateToUtf8Bytes).
std::string truncate_utf8_bytes(const std::string& text, size_t max_bytes) {
    if (max_bytes == 0) return "";
    if (text.size() <= max_bytes) return text;
    size_t i = 0;
    while (i < text.size()) {
        unsigned char c = static_cast<unsigned char>(text[i]);
        size_t cp_bytes = 1;
        if ((c & 0x80) == 0) cp_bytes = 1;
        else if ((c & 0xE0) == 0xC0) cp_bytes = 2;
        else if ((c & 0xF0) == 0xE0) cp_bytes = 3;
        else if ((c & 0xF8) == 0xF0) cp_bytes = 4;
        if (i + cp_bytes > text.size() || i + cp_bytes > max_bytes) {
            break;
        }
        i += cp_bytes;
    }
    return text.substr(0, i);
}

std::string shell_single_quote(const std::string& value) {
    std::string out;
    out.reserve(value.size() + 2);
    out.push_back('\'');
    for (char c : value) {
        if (c == '\'') {
            out.append("'\"'\"'");
        } else {
            out.push_back(c);
        }
    }
    out.push_back('\'');
    return out;
}

bool parse_i64_strict(const std::string& s, int64_t& out) {
    if (s.empty()) return false;
    size_t i = 0;
    if (s[0] == '-') return false;
    if (s[0] == '+') i = 1;
    if (i >= s.size()) return false;
    int64_t val = 0;
    for (; i < s.size(); ++i) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        if (!std::isdigit(c)) return false;
        int d = c - '0';
        if (val > (INT64_MAX - d) / 10) return false;
        val = val * 10 + d;
    }
    out = val;
    return true;
}

} // namespace

extern "C" {

NDM_API int32_t ndm_split_to_ranges(
    int64_t total_size,
    int64_t min_part_size,
    int64_t max_part_count,
    int64_t* out_starts,
    int64_t* out_ends,
    int32_t max_out
) {
    if (total_size < 1 || min_part_size < 1 || max_part_count < 1 ||
        !out_starts || !out_ends || max_out < 1) {
        return -1;
    }
    int64_t min_parts = (total_size + min_part_size - 1) / min_part_size;
    int64_t actual = std::min(max_part_count, min_parts);
    if (actual > max_out) return -2;

    int64_t ideal = total_size / actual;
    int64_t remainder = total_size % actual;
    int64_t start = 0;
    for (int64_t i = 0; i < actual; ++i) {
        int64_t end = start + ideal - 1;
        if (i < remainder) {
            ++end;
        }
        out_starts[i] = start;
        out_ends[i] = end;
        start = end + 1;
    }
    return static_cast<int32_t>(actual);
}

NDM_API int32_t ndm_split_part_midpoint(
    int64_t safe_zone,
    int64_t current_to,
    int64_t* out_reduced_to,
    int64_t* out_new_from
) {
    if (!out_reduced_to || !out_new_from || current_to <= safe_zone) {
        return 0;
    }
    int64_t delta = current_to - safe_zone;
    if (delta < kSafeZoneSize) {
        return 0;
    }
    int64_t safe_zone_to_end = safe_zone + (delta / 2) + (delta % 2);
    if (safe_zone_to_end + 1 > current_to) {
        return 0;
    }
    *out_reduced_to = safe_zone_to_end;
    *out_new_from = safe_zone_to_end + 1;
    return 1;
}

NDM_API int64_t ndm_part_remaining_safe(int64_t current, int64_t safe_zone) {
    if (current > safe_zone) return 0;
    if (safe_zone == INT64_MAX) return INT64_MAX;
    return safe_zone + 1 - current;
}

NDM_API int32_t ndm_part_extend_safe_zone(int64_t current, int64_t part_to, int32_t blind_part, int64_t safe_zone, int64_t* out_safe_zone) {
    if (!out_safe_zone) return -1;
    const int64_t remaining = blind_part ? INT64_MAX : (part_to < current ? part_to - current + 1 : part_to - current + 1);
    if (remaining == 0) { *out_safe_zone = safe_zone; return 0; }
    const int64_t advance = std::min<int64_t>(remaining, kSafeZoneSize);
    const int64_t candidate = safe_zone > INT64_MAX - advance ? INT64_MAX : safe_zone + advance;
    *out_safe_zone = blind_part ? candidate : std::min(candidate, part_to);
    return *out_safe_zone != safe_zone ? 1 : 0;
}

NDM_API int32_t ndm_calc_percent(int64_t proceeded, int64_t content_length) {
    if (content_length == 0) return 0;
    const long double percentage = (static_cast<long double>(proceeded) / static_cast<long double>(content_length)) * 100.0L;
    if (percentage >= static_cast<long double>(INT32_MAX)) return INT32_MAX;
    if (percentage <= static_cast<long double>(INT32_MIN)) return INT32_MIN;
    return static_cast<int32_t>(percentage);
}

NDM_API int64_t ndm_parse_last_modified_ms(const char* header_value) {
    if (!header_value) return -1;
    std::tm parsed{};
    char* end = strptime(header_value, "%a, %d %b %Y %H:%M:%S %Z", &parsed);
    if (!end || *end != '\0') return -1;
    const std::time_t value = timegm(&parsed);
    if (value < 0) return -1;
    return static_cast<int64_t>(value) * 1000;
}

NDM_API int32_t ndm_replace_extension(const char* filename, const char* extension, int32_t append_if_missing, char* out, size_t out_capacity) {
    if (!filename || !extension || !out || out_capacity == 0) return -1;
    std::string name(filename);
    const auto slash = name.find_last_of("/\\");
    const auto dot = name.find_last_of('.');
    const bool has_extension = dot != std::string::npos && (slash == std::string::npos || dot > slash + 0) && dot + 1 < name.size();
    if (!has_extension) {
        if (!append_if_missing) return write_cstr(name, out, out_capacity);
        name += ".";
        name += extension;
    } else {
        name.resize(dot + 1);
        name += extension;
    }
    return write_cstr(name, out, out_capacity);
}

NDM_API int32_t ndm_incomplete_part_filename(
    const char* filename,
    int64_t download_id,
    char* out_name,
    size_t out_len
) {
    if (!filename || !out_name || out_len == 0) return -1;
    std::string name(filename);
    std::string ext = ".dl-" + std::to_string(download_id) + ".ndm.part";
    if (name.size() >= ext.size() &&
        name.compare(name.size() - ext.size(), ext.size(), ext) == 0) {
        return write_cstr(name, out_name, out_len);
    }
    size_t max_base = ext.size() >= kSystemMaxFileBytes ? 0 : (kSystemMaxFileBytes - ext.size());
    std::string trimmed = truncate_utf8_bytes(name, max_base);
    return write_cstr(trimmed + ext, out_name, out_len);
}

NDM_API int32_t ndm_parse_content_range(
    const char* header_value,
    int64_t* out_start,
    int64_t* out_end,
    int64_t* out_total
) {
    if (!header_value || !out_start || !out_end || !out_total) return -1;
    std::string v = trim(header_value);
    std::string lv = to_lower(v);
    if (lv.rfind("bytes ", 0) == 0) {
        v = trim(v.substr(6));
    }
    if (v.empty()) return -1;

    size_t slash = v.find('/');
    if (slash == std::string::npos) return -1;
    std::string range_str = trim(v.substr(0, slash));
    std::string size_str = trim(v.substr(slash + 1));

    int64_t start = -1;
    int64_t end = -1;
    int64_t total = -1;

    if (range_str != "*") {
        size_t dash = range_str.find('-');
        if (dash == std::string::npos) return -1;
        if (!parse_i64_strict(trim(range_str.substr(0, dash)), start)) return -1;
        if (!parse_i64_strict(trim(range_str.substr(dash + 1)), end)) return -1;
        if (end < start) return -1;
    }

    if (size_str != "*") {
        if (!parse_i64_strict(size_str, total)) return -1;
    }

    *out_start = start;
    *out_end = end;
    *out_total = total;
    return 0;
}

NDM_API int32_t ndm_sanitize_filename(
    const char* raw_name,
    char* out_name,
    size_t out_len
) {
    if (!raw_name || !out_name || out_len == 0) return -1;
    std::string name = raw_name;
    // Strip any leading path components
    size_t pos = name.find_last_of("/\\");
    if (pos != std::string::npos) {
        name = name.substr(pos + 1);
    }
    std::string out;
    out.reserve(name.size());
    for (unsigned char c : name) {
        if (c < 0x20 || c == 0x7F) continue;
        if (c == '/' || c == '\\' || c == ':' || c == '*' ||
            c == '?' || c == '"' || c == '<' || c == '>' || c == '|') {
            out.push_back('_');
        } else {
            out.push_back(static_cast<char>(c));
        }
    }
    out = trim(out);
    while (!out.empty() && (out.back() == '.' || out.back() == ' ')) {
        out.pop_back();
    }
    if (out.empty()) out = "download.bin";
    out = truncate_utf8_bytes(out, 220);
    return write_cstr(out, out_name, out_len);
}

NDM_API int32_t ndm_extract_filename_from_disposition(
    const char* disposition,
    char* out_name,
    size_t out_len
) {
    if (!disposition || !out_name || out_len == 0) return -1;
    std::string d(disposition);
    std::string extracted;

    // 1. Prefer RFC 5987 filename*=UTF-8''...
    try {
        std::regex rfc5987(R"(filename\*\s*=\s*(?:utf-8|UTF-8)?'[^']*'([^;\r\n]+))",
                           std::regex::icase);
        std::smatch m;
        if (std::regex_search(d, m, rfc5987) && m.size() >= 2) {
            extracted = percent_decode(trim(m[1].str()));
        }
    } catch (...) {}

    // 2. Fallback to filename="..." or filename=...
    if (extracted.empty()) {
        try {
            std::regex quoted(R"re(filename\s*=\s*"([^"]+)")re", std::regex::icase);
            std::smatch m;
            if (std::regex_search(d, m, quoted) && m.size() >= 2) {
                extracted = m[1].str();
            } else {
                std::regex bare(R"(filename\s*=\s*([^;\r\n"]+))", std::regex::icase);
                if (std::regex_search(d, m, bare) && m.size() >= 2) {
                    extracted = trim(m[1].str());
                }
            }
        } catch (...) {}
    }

    if (extracted.empty()) return 0;
    if (ndm_sanitize_filename(extracted.c_str(), out_name, out_len) != 0) {
        return -2;
    }
    return 1;
}

NDM_API int32_t ndm_is_valid_url(const char* url) {
    if (!url) return 0;
    std::string s = trim(url);
    if (s.empty()) return 0;
    std::string ls = to_lower(s);
    size_t scheme_end = 0;
    if (ls.rfind("https://", 0) == 0) scheme_end = 8;
    else if (ls.rfind("http://", 0) == 0) scheme_end = 7;
    else if (ls.rfind("ftp://", 0) == 0) scheme_end = 6;
    else if (ls.rfind("file://", 0) == 0) return s.size() > 7 ? 1 : 0;
    else return 0;

    if (s.size() <= scheme_end) return 0;
    for (char c : s) {
        if (std::isspace(static_cast<unsigned char>(c))) return 0;
    }
    size_t slash = s.find('/', scheme_end);
    size_t q = s.find('?', scheme_end);
    size_t end = std::min(slash, q);
    std::string host = end == std::string::npos ? s.substr(scheme_end) : s.substr(scheme_end, end - scheme_end);
    return host.empty() ? 0 : 1;
}

NDM_API int32_t ndm_extract_urls(
    const char* text,
    char* out_buf,
    size_t out_len
) {
    if (!text || !out_buf || out_len == 0) return -1;
    std::string input(text);
    std::vector<std::string> urls;
    std::unordered_set<std::string> seen;

    auto add_url = [&](const std::string& u) {
        if (ndm_is_valid_url(u.c_str()) && seen.insert(u).second) {
            urls.push_back(u);
        }
    };

    // Pass 1: line-by-line (matches OG StringUrlExtractor.byEachLine)
    {
        std::istringstream iss(input);
        std::string line;
        while (std::getline(iss, line)) {
            std::string t = trim(line);
            if (!t.empty()) add_url(t);
        }
    }

    // Pass 2: regex fallback (matches OG StringUrlExtractor.byRegex)
    if (urls.empty()) {
        try {
            std::regex re(R"(\b(?:https?|ftp|file)://[-a-zA-Z0-9+&@#/%?=~_|!:,.;]*[-a-zA-Z0-9+&@#/%=~_|])");
            auto begin = std::sregex_iterator(input.begin(), input.end(), re);
            auto end = std::sregex_iterator();
            for (auto it = begin; it != end; ++it) {
                add_url(it->str());
            }
        } catch (...) {}
    }

    std::string joined;
    for (size_t i = 0; i < urls.size(); ++i) {
        if (i > 0) joined.push_back('\n');
        joined.append(urls[i]);
    }
    if (write_cstr(joined, out_buf, out_len) != 0) return -2;
    return static_cast<int32_t>(urls.size());
}

NDM_API int32_t ndm_parse_curl(
    const char* curl_cmd,
    char* out_buf,
    size_t out_len
) {
    if (!curl_cmd || !out_buf || out_len == 0) return -1;
    std::string cmd(curl_cmd);
    std::string url;
    std::vector<std::pair<std::string, std::string>> headers;
    std::string user;
    std::string pass;

    try {
        // Match curl "url" or curl 'url'
        std::regex url_re(R"re(curl\s+(?:"([^"]+)"|'([^']+)'|(\S+)))re");
        std::smatch m;
        if (std::regex_search(cmd, m, url_re)) {
            if (m[1].matched) url = m[1].str();
            else if (m[2].matched) url = m[2].str();
            else if (m[3].matched) url = m[3].str();
        }
        // Match -H "Key: Value" or -H 'Key: Value'
        std::regex h_re(R"re(-H\s+(?:"([^"]+)"|'([^']+)'))re");
        auto h_begin = std::sregex_iterator(cmd.begin(), cmd.end(), h_re);
        auto h_end = std::sregex_iterator();
        for (auto it = h_begin; it != h_end; ++it) {
            std::string h = (*it)[1].matched ? (*it)[1].str() : (*it)[2].str();
            size_t colon = h.find(':');
            if (colon != std::string::npos) {
                headers.emplace_back(trim(h.substr(0, colon)), trim(h.substr(colon + 1)));
            }
        }
        // Match -u / --user
        std::regex u_re(R"re((?:-u|--user)\s+(?:"([^"]+)"|'([^']+)'|(\S+)))re");
        if (std::regex_search(cmd, m, u_re)) {
            std::string spec = m[1].matched ? m[1].str() : (m[2].matched ? m[2].str() : m[3].str());
            size_t colon = spec.find(':');
            if (colon != std::string::npos) {
                user = trim(spec.substr(0, colon));
                pass = trim(spec.substr(colon + 1));
            } else {
                user = trim(spec);
            }
        }
    } catch (...) {
        return -1;
    }

    if (url.empty()) return 0;

    std::ostringstream oss;
    oss << "URL\t" << url << "\n";
    for (const auto& [k, v] : headers) {
        oss << "HEADER\t" << k << "\t" << v << "\n";
    }
    if (!user.empty()) oss << "USER\t" << user << "\n";
    if (!pass.empty()) oss << "PASS\t" << pass << "\n";

    std::string res = oss.str();
    if (!res.empty() && res.back() == '\n') res.pop_back();
    if (write_cstr(res, out_buf, out_len) != 0) return -2;
    return 1;
}

NDM_API int32_t ndm_generate_curl(
    const char* url,
    const char* headers_lines,
    const char* user,
    const char* pass,
    char* out_buf,
    size_t out_len
) {
    if (!url || !out_buf || out_len == 0) return -1;
    std::string out = "curl ";
    out.append(shell_single_quote(url));

    if (headers_lines && headers_lines[0] != '\0') {
        std::istringstream iss(headers_lines);
        std::string line;
        while (std::getline(iss, line)) {
            std::string h = trim(line);
            if (!h.empty()) {
                out.append(" -H ");
                out.append(shell_single_quote(h));
            }
        }
    }
    if (user && user[0] != '\0') {
        std::string spec(user);
        if (pass && pass[0] != '\0') {
            spec.push_back(':');
            spec.append(pass);
        }
        out.append(" -u ");
        out.append(shell_single_quote(spec));
    }
    return write_cstr(out, out_buf, out_len);
}

NDM_API int32_t ndm_should_use_proxy(
    const char* url,
    const char* exclude_patterns_lines
) {
    if (!url || url[0] == '\0') return 1;
    if (!exclude_patterns_lines || exclude_patterns_lines[0] == '\0') return 1;

    std::string url_str(url);
    std::string host;
    size_t scheme = url_str.find("://");
    if (scheme != std::string::npos) {
        size_t start = scheme + 3;
        size_t end = url_str.find_first_of("/?#", start);
        host = end == std::string::npos ? url_str.substr(start) : url_str.substr(start, end - start);
        size_t at = host.rfind('@');
        if (at != std::string::npos) host = host.substr(at + 1);
        size_t colon = host.find(':');
        if (colon != std::string::npos) host = host.substr(0, colon);
    } else {
        host = url_str;
    }

    std::istringstream iss(exclude_patterns_lines);
    std::string pattern;
    while (std::getline(iss, pattern)) {
        std::string p = trim(pattern);
        if (p.empty()) continue;
        if (ndm_wildcard_match(url_str.c_str(), p.c_str()) == 1 ||
            (!host.empty() && ndm_wildcard_match(host.c_str(), p.c_str()) == 1)) {
            return 0; // excluded -> direct
        }
    }
    return 1;
}

NDM_API int64_t ndm_merge_segment_files(
    const char* dest_path,
    const char* part_paths_lines
) {
    if (!dest_path || !part_paths_lines) return -1;
    std::ofstream out(dest_path, std::ios::binary | std::ios::trunc);
    if (!out.is_open()) return -2;

    std::vector<char> buffer(kMergeBufferSize);
    int64_t total_written = 0;

    std::istringstream iss(part_paths_lines);
    std::string part_path;
    while (std::getline(iss, part_path)) {
        std::string p = trim(part_path);
        if (p.empty()) continue;
        std::ifstream in(p, std::ios::binary);
        if (!in.is_open()) {
            out.close();
            std::remove(dest_path);
            return -3;
        }
        while (in) {
            in.read(buffer.data(), static_cast<std::streamsize>(buffer.size()));
            std::streamsize n = in.gcount();
            if (n > 0) {
                out.write(buffer.data(), n);
                if (!out.good()) {
                    out.close();
                    std::remove(dest_path);
                    return -4;
                }
                total_written += n;
            }
        }
    }
    out.flush();
    if (!out.good()) {
        out.close();
        std::remove(dest_path);
        return -5;
    }
    out.close();
    return total_written;
}

NDM_API int64_t ndm_calc_eta_seconds(
    int64_t remaining_bytes,
    int64_t bytes_per_sec
) {
    if (remaining_bytes <= 0) return 0;
    if (bytes_per_sec <= 0) return -1;
    return (remaining_bytes + bytes_per_sec - 1) / bytes_per_sec;
}

NDM_API int32_t ndm_default_categories_tsv(
    const char* base_dir,
    char* out_buf,
    size_t out_len
) {
    if (!base_dir || !out_buf || out_len == 0) return -1;
    std::string base = base_dir;
    while (base.size() > 1 && base.back() == '/') base.pop_back();

    // Exact OG DefaultCategories.kt table
    std::ostringstream oss;
    oss << "Compressed\t" << base << "/Compressed\tzip rar 7z tar gz bz2 xz iso dmg tgz\n"
        << "Programs\t"   << base << "/Programs\tapk exe msi bat sh jar app deb rpm bin\n"
        << "Videos\t"     << base << "/Videos\tmp4 avi mkv mov wmv flv webm m4v 3gp mpeg ts\n"
        << "Music\t"      << base << "/Music\tmp3 wav aac flac ogg aiff wma m4a\n"
        << "Pictures\t"   << base << "/Pictures\tjpg jpeg png gif bmp tiff tif svg webp heic ico raw psd\n"
        << "Documents\t"  << base << "/Documents\tdoc docx pdf txt rtf odt xls xlsx ppt pptx csv epub pages";

    if (write_cstr(oss.str(), out_buf, out_len) != 0) return -2;
    return 6;
}

} // extern "C"

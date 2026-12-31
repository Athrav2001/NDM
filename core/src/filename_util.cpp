#include "neo/filename_util.hpp"

#include <algorithm>
#include <cctype>
#include <sstream>

namespace neo {

namespace {

int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

std::string to_lower(std::string_view sv) {
    std::string out;
    out.reserve(sv.size());
    for (unsigned char c : sv) out.push_back(static_cast<char>(std::tolower(c)));
    return out;
}

std::string trim(std::string_view sv) {
    size_t start = 0;
    while (start < sv.size() && std::isspace(static_cast<unsigned char>(sv[start]))) ++start;
    size_t end = sv.size();
    while (end > start && std::isspace(static_cast<unsigned char>(sv[end - 1]))) --end;
    return std::string(sv.substr(start, end - start));
}

} // namespace

std::string url_decode(std::string_view input) {
    std::string out;
    out.reserve(input.size());
    for (size_t i = 0; i < input.size(); ++i) {
        if (input[i] == '%' && i + 2 < input.size()) {
            int hi = hex_val(input[i + 1]);
            int lo = hex_val(input[i + 2]);
            if (hi >= 0 && lo >= 0) {
                out.push_back(static_cast<char>((hi << 4) | lo));
                i += 2;
                continue;
            }
        }
        out.push_back(input[i]);
    }
    return out;
}

std::string decode_content_disposition_filename(std::string_view header_value) {
    if (header_value.empty()) return {};

    // First look for RFC 5987 filename*=UTF-8''...
    std::string lower = to_lower(header_value);
    size_t star = lower.find("filename*");
    if (star != std::string::npos) {
        size_t eq = header_value.find('=', star);
        if (eq != std::string::npos) {
            size_t end = header_value.find(';', eq + 1);
            std::string val = trim(header_value.substr(eq + 1, end == std::string::npos ? std::string::npos : end - eq - 1));
            if (val.size() >= 2 && val.front() == '"' && val.back() == '"') {
                val = val.substr(1, val.size() - 2);
            }
            size_t quote2 = val.find("''");
            if (quote2 != std::string::npos) {
                val = val.substr(quote2 + 2);
            }
            return url_decode(val);
        }
    }

    // Fallback to filename="..." or filename=...
    size_t pos = lower.find("filename");
    if (pos != std::string::npos) {
        size_t eq = header_value.find('=', pos);
        if (eq != std::string::npos) {
            size_t end = header_value.find(';', eq + 1);
            std::string val = trim(header_value.substr(eq + 1, end == std::string::npos ? std::string::npos : end - eq - 1));
            if (val.size() >= 2 && val.front() == '"' && val.back() == '"') {
                val = val.substr(1, val.size() - 2);
            }
            return val;
        }
    }

    return {};
}

std::string sanitize_filename(std::string_view name, std::string_view fallback) {
    std::string cleaned;
    cleaned.reserve(name.size());

    for (unsigned char c : name) {
        if (c < 0x20 || c == '<' || c == '>' || c == ':' || c == '"' ||
            c == '/' || c == '\\' || c == '|' || c == '?' || c == '*') {
            cleaned.push_back('_');
        } else {
            cleaned.push_back(static_cast<char>(c));
        }
    }

    cleaned = trim(cleaned);
    while (!cleaned.empty() && (cleaned.back() == '.' || cleaned.back() == ' ')) {
        cleaned.pop_back();
    }

    // Prevent path traversal names.
    if (cleaned.empty() || cleaned == "." || cleaned == "..") {
        return std::string(fallback);
    }

    // Keep filenames within filesystem limits (200 bytes safe margin).
    if (cleaned.size() > 200) {
        size_t dot = cleaned.rfind('.');
        if (dot != std::string::npos && cleaned.size() - dot <= 16) {
            std::string ext = cleaned.substr(dot);
            cleaned = cleaned.substr(0, 200 - ext.size()) + ext;
        } else {
            cleaned.resize(200);
        }
    }
    return cleaned;
}

bool is_valid_filename(std::string_view candidate) {
    if (candidate.empty() || candidate == "." || candidate == "..") return false;
    for (unsigned char c : candidate) {
        if (c < 0x20 || c == '/' || c == '\\' || c == ':' || c == '*' ||
            c == '?' || c == '"' || c == '<' || c == '>' || c == '|') {
            return false;
        }
    }
    return true;
}

bool is_http_url(std::string_view url) {
    std::string lower = to_lower(url);
    return lower.rfind("http://", 0) == 0 || lower.rfind("https://", 0) == 0;
}

bool is_hls_url(std::string_view url, std::string_view content_type) {
    std::string ct = to_lower(content_type);
    if (ct.find("mpegurl") != std::string::npos || ct.find("x-mpegurl") != std::string::npos) {
        return true;
    }
    std::string lower = to_lower(url);
    size_t q = lower.find_first_of("?#");
    if (q != std::string::npos) lower.resize(q);
    return lower.size() >= 5 && lower.compare(lower.size() - 5, 5, ".m3u8") == 0;
}

std::string extract_host(std::string_view url) {
    std::string_view rest = url;
    size_t scheme = rest.find("://");
    if (scheme != std::string_view::npos) {
        rest = rest.substr(scheme + 3);
    }
    size_t end = rest.find_first_of("/?#");
    if (end != std::string_view::npos) {
        rest = rest.substr(0, end);
    }
    // Strip userinfo if present.
    size_t at = rest.rfind('@');
    if (at != std::string_view::npos) {
        rest = rest.substr(at + 1);
    }
    // Strip port (handling IPv6 brackets).
    if (!rest.empty() && rest.front() == '[') {
        size_t close = rest.find(']');
        if (close != std::string_view::npos) {
            return to_lower(rest.substr(1, close - 1));
        }
    }
    size_t colon = rest.find(':');
    if (colon != std::string_view::npos) {
        rest = rest.substr(0, colon);
    }
    return to_lower(rest);
}

std::string filename_from_url(std::string_view url, std::string_view fallback) {
    size_t scheme = url.find("://");
    std::string_view rest = (scheme != std::string_view::npos) ? url.substr(scheme + 3) : url;
    size_t q = rest.find_first_of("?#");
    if (q != std::string_view::npos) rest = rest.substr(0, q);
    size_t slash = rest.rfind('/');
    if (slash == std::string_view::npos || slash + 1 >= rest.size()) {
        return std::string(fallback);
    }
    std::string decoded = url_decode(rest.substr(slash + 1));
    return sanitize_filename(decoded, fallback);
}

std::string resolve_url(std::string_view base_url, std::string_view relative_url) {
    std::string rel = trim(relative_url);
    if (rel.empty()) return std::string(base_url);
    if (is_http_url(rel)) return rel;

    size_t scheme_end = base_url.find("://");
    if (scheme_end == std::string_view::npos) return rel;

    std::string_view scheme = base_url.substr(0, scheme_end);
    size_t auth_start = scheme_end + 3;
    size_t path_start = base_url.find('/', auth_start);
    std::string_view origin = (path_start == std::string_view::npos)
                                  ? base_url
                                  : base_url.substr(0, path_start);

    if (rel.rfind("//", 0) == 0) {
        return std::string(scheme) + ":" + rel;
    }
    if (rel.front() == '/') {
        return std::string(origin) + rel;
    }

    std::string_view base_path = (path_start == std::string_view::npos)
                                     ? std::string_view("/")
                                     : base_url.substr(path_start);
    size_t q = base_path.find_first_of("?#");
    if (q != std::string_view::npos) base_path = base_path.substr(0, q);

    size_t last_slash = base_path.rfind('/');
    std::string_view dir = (last_slash == std::string_view::npos)
                               ? std::string_view("/")
                               : base_path.substr(0, last_slash + 1);
    return std::string(origin) + std::string(dir) + rel;
}

std::string join_path(std::string_view dir, std::string_view name) {
    if (dir.empty()) return std::string(name);
    std::string out(dir);
    if (out.back() != '/' && out.back() != '\\') out.push_back('/');
    out.append(name);
    return out;
}

std::string extension_for_content_type(std::string_view content_type) {
    std::string ct = to_lower(content_type);
    size_t semi = ct.find(';');
    if (semi != std::string::npos) ct.resize(semi);
    ct = trim(ct);

    if (ct == "video/mp4") return ".mp4";
    if (ct == "video/webm") return ".webm";
    if (ct == "video/x-matroska") return ".mkv";
    if (ct == "video/mp2t") return ".ts";
    if (ct == "audio/mpeg") return ".mp3";
    if (ct == "audio/mp4" || ct == "audio/aac") return ".m4a";
    if (ct == "audio/ogg") return ".ogg";
    if (ct == "application/pdf") return ".pdf";
    if (ct == "application/zip") return ".zip";
    if (ct == "application/vnd.android.package-archive") return ".apk";
    if (ct == "application/x-mpegurl" || ct == "application/vnd.apple.mpegurl") return ".m3u8";
    if (ct == "image/jpeg") return ".jpg";
    if (ct == "image/png") return ".png";
    if (ct == "image/webp") return ".webp";
    if (ct == "text/plain") return ".txt";
    if (ct == "application/json") return ".json";
    return "";
}

} // namespace neo

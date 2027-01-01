#include "ndm_core.hpp"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <climits>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>
#include <vector>

namespace ndm::core {

namespace {

constexpr size_t kSystemMaxFileBytes = 255;
constexpr size_t kMergeBufferSize = 256 * 1024;

int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

bool parse_i64_nonneg(const std::string& s, int64_t& out) {
    if (s.empty()) return false;
    int64_t val = 0;
    for (unsigned char c : s) {
        if (!std::isdigit(c)) return false;
        const int d = c - '0';
        if (val > (INT64_MAX - d) / 10) return false;
        val = val * 10 + d;
    }
    out = val;
    return true;
}

bool wildcard_match_ci(const char* text, const char* pattern) {
    const char* s = text;
    const char* p = pattern;
    const char* star = nullptr;
    const char* ss = nullptr;
    while (*s) {
        const unsigned char sc = static_cast<unsigned char>(std::tolower(static_cast<unsigned char>(*s)));
        const unsigned char pc = static_cast<unsigned char>(std::tolower(static_cast<unsigned char>(*p)));
        if (*p == '?' || (*p && pc == sc)) {
            ++s;
            ++p;
        } else if (*p == '*') {
            star = p++;
            ss = s;
        } else if (star) {
            p = star + 1;
            s = ++ss;
        } else {
            return false;
        }
    }
    while (*p == '*') ++p;
    return *p == '\0';
}

bool extract_rfc5987_filename(const std::string& disposition, std::string& out) {
    const std::string lower = to_lower(disposition);
    const size_t key = lower.find("filename*");
    if (key == std::string::npos) return false;
    size_t eq = lower.find('=', key + 9);
    if (eq == std::string::npos) return false;
    size_t pos = eq + 1;
    while (pos < disposition.size() && std::isspace(static_cast<unsigned char>(disposition[pos]))) ++pos;
    size_t end = disposition.find(';', pos);
    std::string raw = trim(end == std::string::npos ? disposition.substr(pos) : disposition.substr(pos, end - pos));
    if (raw.size() >= 2 && raw.front() == '"' && raw.back() == '"') {
        raw = raw.substr(1, raw.size() - 2);
    }
    const size_t q1 = raw.find('\'');
    if (q1 != std::string::npos) {
        const size_t q2 = raw.find('\'', q1 + 1);
        if (q2 != std::string::npos) {
            raw = raw.substr(q2 + 1);
        }
    }
    out = percent_decode(raw);
    return !out.empty();
}

bool extract_basic_filename(const std::string& disposition, std::string& out) {
    const std::string lower = to_lower(disposition);
    size_t search = 0;
    while (search < lower.size()) {
        const size_t key = lower.find("filename", search);
        if (key == std::string::npos) return false;
        const size_t after = key + 8;
        if (after < lower.size() && lower[after] == '*') {
            search = after + 1;
            continue;
        }
        size_t pos = after;
        while (pos < lower.size() && std::isspace(static_cast<unsigned char>(lower[pos]))) ++pos;
        if (pos >= lower.size() || lower[pos] != '=') {
            search = after;
            continue;
        }
        ++pos;
        while (pos < disposition.size() && std::isspace(static_cast<unsigned char>(disposition[pos]))) ++pos;
        if (pos >= disposition.size()) return false;
        if (disposition[pos] == '"') {
            ++pos;
            std::string val;
            bool escaped = false;
            while (pos < disposition.size()) {
                const char c = disposition[pos++];
                if (!escaped && c == '\\') {
                    escaped = true;
                    continue;
                }
                if (!escaped && c == '"') break;
                escaped = false;
                val.push_back(c);
            }
            out = val;
            return !out.empty();
        }
        const size_t end = disposition.find(';', pos);
        out = trim(end == std::string::npos ? disposition.substr(pos) : disposition.substr(pos, end - pos));
        return !out.empty();
    }
    return false;
}

} // namespace

// ---- Shared string & URL helpers ----
std::string trim(const std::string& s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) ++start;
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) --end;
    return s.substr(start, end - start);
}

std::string to_lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
    });
    return s;
}

std::string extract_host(const std::string& url) {
    std::string u = trim(url);
    const size_t scheme = u.find("://");
    const size_t start = scheme == std::string::npos ? 0 : scheme + 3;
    const size_t end = u.find_first_of("/?#", start);
    std::string auth = end == std::string::npos ? u.substr(start) : u.substr(start, end - start);
    const size_t at = auth.rfind('@');
    if (at != std::string::npos) auth = auth.substr(at + 1);
    if (!auth.empty() && auth.front() == '[') {
        const size_t close = auth.find(']');
        if (close != std::string::npos) return to_lower(auth.substr(0, close + 1));
    }
    const size_t colon = auth.find(':');
    if (colon != std::string::npos) auth = auth.substr(0, colon);
    return to_lower(auth);
}

std::string strip_www(const std::string& host) {
    if (host.rfind("www.", 0) == 0) return host.substr(4);
    return host;
}

std::string resolve_url(const std::string& base_url, const std::string& ref) {
    const std::string r = trim(ref);
    if (r.empty()) return "";
    const std::string lr = to_lower(r);
    if (lr.rfind("http://", 0) == 0 || lr.rfind("https://", 0) == 0) return r;
    if (r.rfind("//", 0) == 0) {
        const size_t scheme_end = base_url.find(':');
        if (scheme_end != std::string::npos) {
            return base_url.substr(0, scheme_end + 1) + r;
        }
        return "https:" + r;
    }

    std::string clean_base = base_url;
    const size_t hash = clean_base.find('#');
    if (hash != std::string::npos) clean_base = clean_base.substr(0, hash);
    const size_t q = clean_base.find('?');
    if (q != std::string::npos) clean_base = clean_base.substr(0, q);

    const size_t scheme_pos = clean_base.find("://");
    if (scheme_pos == std::string::npos) return r;
    const size_t host_end = clean_base.find('/', scheme_pos + 3);
    const std::string origin = host_end == std::string::npos
        ? clean_base
        : clean_base.substr(0, host_end);

    if (r.front() == '/') return origin + r;

    const size_t last_slash = clean_base.rfind('/');
    std::string dir = (last_slash != std::string::npos && last_slash >= scheme_pos + 3)
        ? clean_base.substr(0, last_slash + 1)
        : (origin + "/");
    return dir + r;
}

bool wildcard_match(const std::string& text, const std::string& pattern) {
    return wildcard_match_ci(text.c_str(), pattern.c_str());
}

std::string json_escape(const std::string& value) {
    std::string out;
    out.reserve(value.size() + 2);
    for (unsigned char c : value) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    static constexpr char kHex[] = "0123456789abcdef";
                    out += "\\u00";
                    out.push_back(kHex[(c >> 4) & 0xF]);
                    out.push_back(kHex[c & 0xF]);
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    return out;
}

std::string percent_decode(const std::string& in) {
    std::string out;
    out.reserve(in.size());
    for (size_t i = 0; i < in.size(); ++i) {
        if (in[i] == '%' && i + 2 < in.size()) {
            const int hi = hex_val(in[i + 1]);
            const int lo = hex_val(in[i + 2]);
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

std::string url_encode(const std::string& in) {
    static constexpr char kHex[] = "0123456789ABCDEF";
    std::string out;
    out.reserve(in.size() * 3);
    for (unsigned char c : in) {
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

std::string truncate_utf8_bytes(const std::string& text, size_t max_bytes) {
    if (max_bytes == 0) return "";
    if (text.size() <= max_bytes) return text;
    size_t i = 0;
    while (i < text.size()) {
        const unsigned char c = static_cast<unsigned char>(text[i]);
        size_t cp_bytes = 1;
        if ((c & 0x80) == 0) cp_bytes = 1;
        else if ((c & 0xE0) == 0xC0) cp_bytes = 2;
        else if ((c & 0xF0) == 0xE0) cp_bytes = 3;
        else if ((c & 0xF8) == 0xF0) cp_bytes = 4;
        if (i + cp_bytes > text.size() || i + cp_bytes > max_bytes) break;
        i += cp_bytes;
    }
    return text.substr(0, i);
}

bool CaseInsensitiveLess::operator()(const std::string& a, const std::string& b) const {
    const size_t n = std::min(a.size(), b.size());
    for (size_t i = 0; i < n; ++i) {
        const unsigned char ca = static_cast<unsigned char>(std::tolower(static_cast<unsigned char>(a[i])));
        const unsigned char cb = static_cast<unsigned char>(std::tolower(static_cast<unsigned char>(b[i])));
        if (ca != cb) return ca < cb;
    }
    return a.size() < b.size();
}

HeaderMap parse_header_lines(const std::string& lines) {
    HeaderMap out;
    std::istringstream iss(lines);
    std::string line;
    while (std::getline(iss, line)) {
        const size_t colon = line.find(':');
        if (colon == std::string::npos || colon == 0) continue;
        // Day-1 fix [a]: strictly trim BOTH key and value whitespace
        std::string key = trim(line.substr(0, colon));
        std::string value = trim(line.substr(colon + 1));
        if (!key.empty() && !value.empty()) {
            out[key] = value;
        }
    }
    return out;
}

std::string format_header_lines(const HeaderMap& headers) {
    std::string out;
    for (const auto& [k, v] : headers) {
        const std::string tk = trim(k);
        const std::string tv = trim(v);
        if (!tk.empty() && !tv.empty()) {
            out += tk;
            out += ": ";
            out += tv;
            out.push_back('\n');
        }
    }
    return out;
}

// ---- Storage / File utilities ----
bool parse_content_range(const std::string& header_value, ContentRangeInfo& out) {
    std::string v = trim(header_value);
    const std::string lv = to_lower(v);
    if (lv.rfind("bytes ", 0) == 0) {
        v = trim(v.substr(6));
    }
    if (v.empty()) return false;
    const size_t slash = v.find('/');
    if (slash == std::string::npos) return false;
    const std::string range_str = trim(v.substr(0, slash));
    const std::string size_str = trim(v.substr(slash + 1));

    ContentRangeInfo info;
    if (range_str != "*") {
        const size_t dash = range_str.find('-');
        if (dash == std::string::npos) return false;
        if (!parse_i64_nonneg(trim(range_str.substr(0, dash)), info.start)) return false;
        if (!parse_i64_nonneg(trim(range_str.substr(dash + 1)), info.end)) return false;
        if (info.end < info.start) return false;
    }
    if (size_str != "*") {
        if (!parse_i64_nonneg(size_str, info.total)) return false;
    }
    out = info;
    return true;
}

std::string sanitize_filename(const std::string& raw_name) {
    std::string name = raw_name;
    const size_t slash = name.find_last_of("/\\");
    if (slash != std::string::npos) name = name.substr(slash + 1);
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
    while (!out.empty() && (out.back() == '.' || out.back() == ' ')) out.pop_back();
    if (out.empty()) out = "download.bin";
    return truncate_utf8_bytes(out, 220);
}

std::string extract_filename_from_disposition(const std::string& disposition) {
    std::string extracted;
    if (!extract_rfc5987_filename(disposition, extracted)) {
        if (!extract_basic_filename(disposition, extracted)) {
            return "";
        }
    }
    return sanitize_filename(extracted);
}

std::string incomplete_part_filename(const std::string& filename, int64_t download_id) {
    const std::string ext = ".dl-" + std::to_string(download_id) + ".ndm.part";
    if (filename.size() >= ext.size() &&
        filename.compare(filename.size() - ext.size(), ext.size(), ext) == 0) {
        return filename;
    }
    const size_t max_base = ext.size() >= kSystemMaxFileBytes ? 0 : (kSystemMaxFileBytes - ext.size());
    return truncate_utf8_bytes(filename, max_base) + ext;
}

std::string resolve_duplicate_path(const std::string& target_dir, const std::string& filename, int32_t strategy) {
    const std::string clean_name = sanitize_filename(filename);
    std::filesystem::path dir(target_dir);
    std::filesystem::path candidate = dir / clean_name;

    if (strategy == 1 || !file_exists_on_disk(candidate.string())) {
        return candidate.string();
    }
    if (strategy == 2) {
        return ""; // Abort
    }

    const size_t dot = clean_name.rfind('.');
    const bool has_ext = dot != std::string::npos && dot > 0;
    const std::string base = has_ext ? clean_name.substr(0, dot) : clean_name;
    const std::string ext = has_ext ? clean_name.substr(dot) : "";

    for (int counter = 1; counter < 10000; ++counter) {
        const std::string next_name = base + "_" + std::to_string(counter) + ext;
        std::filesystem::path next_path = dir / next_name;
        if (!file_exists_on_disk(next_path.string())) {
            return next_path.string();
        }
    }
    return (dir / (base + "_" + std::to_string(std::rand()) + ext)).string();
}

int64_t get_free_disk_bytes(const std::string& dir_path) {
    if (dir_path.empty()) return -1;
    std::error_code ec;
    std::filesystem::path probe(dir_path);
    while (!std::filesystem::exists(probe, ec) && probe.has_parent_path() && probe != probe.parent_path()) {
        probe = probe.parent_path();
    }
    struct statvfs st {};
    if (::statvfs(probe.c_str(), &st) != 0) return -1;
    return static_cast<int64_t>(st.f_bavail) * static_cast<int64_t>(st.f_frsize);
}

bool check_storage_space(int64_t required_bytes, int64_t free_bytes, int64_t safety_margin_bytes) {
    if (free_bytes < 0 || required_bytes <= 0) return true;
    const int64_t margin = safety_margin_bytes > 0 ? safety_margin_bytes : 0;
    return free_bytes >= (required_bytes + margin);
}

bool preallocate_file(const std::string& file_path, int64_t size_bytes) {
    if (file_path.empty() || size_bytes < 0) return false;
    std::error_code ec;
    const std::filesystem::path p(file_path);
    if (p.has_parent_path()) {
        std::filesystem::create_directories(p.parent_path(), ec);
    }
    const int fd = ::open(file_path.c_str(), O_CREAT | O_RDWR, 0644);
    if (fd < 0) return false;
    int rc = 0;
    if (size_bytes > 0) {
#if defined(__linux__) || defined(__ANDROID__)
        rc = ::posix_fallocate(fd, 0, static_cast<off_t>(size_bytes));
        if (rc != 0) {
            rc = ::ftruncate(fd, static_cast<off_t>(size_bytes)) == 0 ? 0 : -1;
        }
#else
        rc = ::ftruncate(fd, static_cast<off_t>(size_bytes)) == 0 ? 0 : -1;
#endif
    }
    ::close(fd);
    return rc == 0;
}

bool atomic_write_file(const std::string& dest_path, const std::string& content) {
    if (dest_path.empty()) return false;
    std::error_code ec;
    const std::filesystem::path dest(dest_path);
    if (dest.has_parent_path()) {
        std::filesystem::create_directories(dest.parent_path(), ec);
    }
    const std::string tmp_path = dest_path + ".tmp";
    const int fd = ::open(tmp_path.c_str(), O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (fd < 0) return false;

    size_t written = 0;
    while (written < content.size()) {
        const ssize_t n = ::write(fd, content.data() + written, content.size() - written);
        if (n < 0) {
            if (errno == EINTR) continue;
            ::close(fd);
            ::unlink(tmp_path.c_str());
            return false;
        }
        written += static_cast<size_t>(n);
    }
    const bool synced = (::fsync(fd) == 0);
    ::close(fd);
    if (!synced || ::rename(tmp_path.c_str(), dest_path.c_str()) != 0) {
        ::unlink(tmp_path.c_str());
        return false;
    }
    return true;
}

bool read_entire_file(const std::string& file_path, std::string& out_content) {
    std::ifstream in(file_path, std::ios::binary);
    if (!in.is_open()) return false;
    std::ostringstream oss;
    oss << in.rdbuf();
    out_content = oss.str();
    return in.good() || in.eof();
}

bool file_exists_on_disk(const std::string& file_path) {
    if (file_path.empty()) return false;
    struct stat st {};
    if (::stat(file_path.c_str(), &st) != 0) return false;
    return S_ISREG(st.st_mode);
}

int64_t file_size_bytes(const std::string& file_path) {
    if (file_path.empty()) return -1;
    struct stat st {};
    if (::stat(file_path.c_str(), &st) != 0) return -1;
    return static_cast<int64_t>(st.st_size);
}

int64_t merge_segment_files(const std::string& dest_path, const std::vector<std::string>& part_paths) {
    if (dest_path.empty()) return -1;
    std::error_code ec;
    const std::filesystem::path dest(dest_path);
    if (dest.has_parent_path()) {
        std::filesystem::create_directories(dest.parent_path(), ec);
    }
    const std::string tmp_dest = dest_path + ".merging";
    std::ofstream out(tmp_dest, std::ios::binary | std::ios::trunc);
    if (!out.is_open()) return -2;

    std::vector<char> buffer(kMergeBufferSize);
    int64_t total_written = 0;

    for (const auto& part_path : part_paths) {
        const std::string p = trim(part_path);
        if (p.empty()) continue;
        std::ifstream in(p, std::ios::binary);
        if (!in.is_open()) {
            out.close();
            std::remove(tmp_dest.c_str());
            return -3;
        }
        while (in) {
            in.read(buffer.data(), static_cast<std::streamsize>(buffer.size()));
            const std::streamsize n = in.gcount();
            if (n > 0) {
                out.write(buffer.data(), n);
                if (!out.good()) {
                    out.close();
                    std::remove(tmp_dest.c_str());
                    return -4;
                }
                total_written += n;
            }
        }
    }
    out.flush();
    if (!out.good()) {
        out.close();
        std::remove(tmp_dest.c_str());
        return -5;
    }
    out.close();
    if (std::rename(tmp_dest.c_str(), dest_path.c_str()) != 0) {
        std::remove(tmp_dest.c_str());
        return -6;
    }
    return total_written;
}

std::string default_categories_tsv(const std::string& base_dir) {
    std::string base = base_dir;
    while (base.size() > 1 && base.back() == '/') base.pop_back();
    std::ostringstream oss;
    oss << "Compressed\t" << base << "/Compressed\tzip rar 7z tar gz bz2 xz iso dmg tgz\n"
        << "Programs\t"   << base << "/Programs\tapk exe msi bat sh jar app deb rpm bin\n"
        << "Videos\t"     << base << "/Videos\tmp4 avi mkv mov wmv flv webm m4v 3gp mpeg ts\n"
        << "Music\t"      << base << "/Music\tmp3 wav aac flac ogg aiff wma m4a\n"
        << "Pictures\t"   << base << "/Pictures\tjpg jpeg png gif bmp tiff tif svg webp heic ico raw psd\n"
        << "Documents\t"  << base << "/Documents\tdoc docx pdf txt rtf odt xls xlsx ppt pptx csv epub pages";
    return oss.str();
}

std::string match_category_ext(const std::string& filename, const std::string& url, const std::string& ext_map_lines) {
    std::string name = filename;
    if (name.empty() && !url.empty()) {
        std::string clean = url;
        const size_t q = clean.find_first_of("?#");
        if (q != std::string::npos) clean = clean.substr(0, q);
        const size_t slash = clean.rfind('/');
        if (slash != std::string::npos) name = clean.substr(slash + 1);
    }
    const std::string lower_name = to_lower(name);
    const size_t dot = lower_name.rfind('.');
    const std::string ext = (dot != std::string::npos && dot + 1 < lower_name.size())
        ? lower_name.substr(dot + 1)
        : "";

    std::istringstream iss(ext_map_lines);
    std::string line;
    while (std::getline(iss, line)) {
        const std::string t = trim(line);
        if (t.empty()) continue;
        const size_t eq = t.find('=');
        if (eq == std::string::npos) continue;
        const std::string category = trim(t.substr(0, eq));
        std::istringstream tokens(t.substr(eq + 1));
        std::string tok;
        while (tokens >> tok) {
            std::string lt = to_lower(trim(tok));
            if (lt.empty()) continue;
            if (!lt.empty() && lt.front() == '.') lt = lt.substr(1);
            if (lt.find('*') != std::string::npos || lt.find('?') != std::string::npos) {
                if (wildcard_match(lower_name, lt) || (!url.empty() && wildcard_match(url, lt))) {
                    return category;
                }
            } else if (!ext.empty() && ext == lt) {
                return category;
            }
        }
    }
    return "";
}

} // namespace ndm::core

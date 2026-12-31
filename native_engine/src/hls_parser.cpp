#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <iomanip>
#include <sstream>
#include <string>
#include <vector>

namespace ndm::hls {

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

std::string sanitize_field(std::string s) {
    std::replace(s.begin(), s.end(), '\t', ' ');
    std::replace(s.begin(), s.end(), '\n', ' ');
    std::replace(s.begin(), s.end(), '\r', ' ');
    return s;
}

std::string extract_attr(const std::string& line, const std::string& key) {
    std::string needle = key + "=";
    size_t pos = line.find(needle);
    if (pos == std::string::npos) return "";
    pos += needle.size();
    if (pos >= line.size()) return "";
    if (line[pos] == '"') {
        size_t end = line.find('"', pos + 1);
        if (end == std::string::npos) return "";
        return line.substr(pos + 1, end - pos - 1);
    }
    size_t end = line.find(',', pos);
    return end == std::string::npos ? line.substr(pos) : line.substr(pos, end - pos);
}

std::string resolve_url(const std::string& base, const std::string& ref) {
    std::string r = trim(ref);
    if (r.empty()) return "";
    if (r.find("http://") == 0 || r.find("https://") == 0) return r;
    if (r.rfind("//", 0) == 0) {
        auto scheme_end = base.find(':');
        if (scheme_end != std::string::npos) {
            return base.substr(0, scheme_end + 1) + r;
        }
        return "https:" + r;
    }

    std::string clean_base = base;
    auto q = clean_base.find('?');
    if (q != std::string::npos) clean_base = clean_base.substr(0, q);
    auto hash = clean_base.find('#');
    if (hash != std::string::npos) clean_base = clean_base.substr(0, hash);

    auto scheme_pos = clean_base.find("://");
    if (scheme_pos == std::string::npos) return r;
    auto host_end = clean_base.find('/', scheme_pos + 3);
    std::string origin = (host_end == std::string::npos)
        ? clean_base
        : clean_base.substr(0, host_end);

    if (r[0] == '/') {
        return origin + r;
    }

    std::string dir = clean_base;
    auto last_slash = dir.rfind('/');
    if (last_slash != std::string::npos && last_slash >= scheme_pos + 3) {
        dir = dir.substr(0, last_slash + 1);
    } else {
        dir = origin + "/";
    }
    return dir + r;
}

} // namespace

int parse_playlist(const std::string& text, const std::string& base_url, std::string& out) {
    if (text.empty()) return -1;

    std::istringstream iss(text);
    std::string raw_line;
    std::vector<std::string> lines;
    while (std::getline(iss, raw_line)) {
        std::string t = trim(raw_line);
        if (!t.empty()) lines.push_back(t);
    }
    if (lines.empty()) return -1;

    bool is_master = false;
    for (const auto& l : lines) {
        if (l.rfind("#EXT-X-STREAM-INF:", 0) == 0) {
            is_master = true;
            break;
        }
    }

    std::ostringstream oss;
    if (is_master) {
        oss << "TYPE\tMASTER\n";
        for (size_t i = 0; i < lines.size(); ++i) {
            const auto& l = lines[i];
            if (l.rfind("#EXT-X-MEDIA:", 0) == 0) {
                std::string type = extract_attr(l, "TYPE");
                if (to_lower(type) == "audio") {
                    std::string uri = extract_attr(l, "URI");
                    if (!uri.empty()) {
                        std::string name = sanitize_field(extract_attr(l, "NAME"));
                        std::string lang = sanitize_field(extract_attr(l, "LANGUAGE"));
                        oss << "AUDIO\t"
                            << (name.empty() ? "Audio Track" : name) << '\t'
                            << (lang.empty() ? "und" : lang) << '\t'
                            << resolve_url(base_url, uri) << '\n';
                    }
                }
            } else if (l.rfind("#EXT-X-STREAM-INF:", 0) == 0) {
                std::string res = sanitize_field(extract_attr(l, "RESOLUTION"));
                std::string bw = sanitize_field(extract_attr(l, "BANDWIDTH"));
                std::string codecs = sanitize_field(extract_attr(l, "CODECS"));
                // Next non-comment line is the variant URL
                for (size_t j = i + 1; j < lines.size(); ++j) {
                    if (lines[j][0] != '#') {
                        oss << "VARIANT\t"
                            << (res.empty() ? "Auto" : res) << '\t'
                            << (bw.empty() ? "0" : bw) << '\t'
                            << (codecs.empty() ? "HLS" : codecs) << '\t'
                            << resolve_url(base_url, lines[j]) << '\n';
                        i = j;
                        break;
                    }
                }
            }
        }
        out = oss.str();
        return 0;
    }

    // Media playlist
    double total_sec = 0.0;
    bool encrypted = false;
    long long media_seq = 0;
    std::string key_method;
    std::string key_uri;
    std::string key_iv;
    std::string init_uri;
    std::vector<std::string> segments;

    for (const auto& l : lines) {
        if (l.rfind("#EXTINF:", 0) == 0) {
            std::string num = l.substr(8);
            auto comma = num.find(',');
            if (comma != std::string::npos) num = num.substr(0, comma);
            total_sec += std::strtod(num.c_str(), nullptr);
        } else if (l.rfind("#EXT-X-MEDIA-SEQUENCE:", 0) == 0) {
            media_seq = std::strtoll(l.substr(22).c_str(), nullptr, 10);
        } else if (l.rfind("#EXT-X-KEY:", 0) == 0) {
            std::string method = to_lower(extract_attr(l, "METHOD"));
            if (!method.empty() && method != "none") {
                encrypted = true;
                key_method = sanitize_field(extract_attr(l, "METHOD"));
                std::string raw_uri = extract_attr(l, "URI");
                if (!raw_uri.empty()) key_uri = resolve_url(base_url, raw_uri);
                key_iv = sanitize_field(extract_attr(l, "IV"));
            }
        } else if (l.rfind("#EXT-X-MAP:", 0) == 0) {
            std::string uri = extract_attr(l, "URI");
            if (!uri.empty()) init_uri = resolve_url(base_url, uri);
        } else if (l[0] != '#') {
            segments.push_back(resolve_url(base_url, l));
        }
    }

    if (segments.empty()) return -2;

    oss << "TYPE\tMEDIA\t" << static_cast<long long>(std::llround(total_sec)) << '\t'
        << (encrypted ? 1 : 0) << '\n';
    if (media_seq > 0) {
        oss << "SEQ\t" << media_seq << '\n';
    }
    if (!key_method.empty() && !key_uri.empty()) {
        oss << "KEY\t" << key_method << '\t' << key_uri << '\t' << key_iv << '\n';
    }
    if (!init_uri.empty()) {
        oss << "INIT\t" << init_uri << '\n';
    }
    for (const auto& seg : segments) {
        oss << "SEG\t" << seg << '\n';
    }
    out = oss.str();
    return 0;
}

} // namespace ndm::hls

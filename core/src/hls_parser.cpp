#include "neo/hls_parser.hpp"

#include "neo/filename_util.hpp"
#include <cctype>
#include <cstdlib>

namespace neo {

namespace {

std::string trim(std::string_view sv) {
    size_t s = 0;
    while (s < sv.size() && std::isspace(static_cast<unsigned char>(sv[s]))) ++s;
    size_t e = sv.size();
    while (e > s && std::isspace(static_cast<unsigned char>(sv[e - 1]))) --e;
    return std::string(sv.substr(s, e - s));
}

std::string get_attr(std::string_view attrs, std::string_view key) {
    std::string pattern = std::string(key) + "=";
    size_t pos = attrs.find(pattern);
    while (pos != std::string_view::npos) {
        if (pos == 0 || attrs[pos - 1] == ',' || attrs[pos - 1] == ' ' || attrs[pos - 1] == ':') {
            break;
        }
        pos = attrs.find(pattern, pos + 1);
    }
    if (pos == std::string_view::npos) return {};
    size_t val_start = pos + pattern.size();
    if (val_start >= attrs.size()) return {};
    if (attrs[val_start] == '"') {
        size_t val_end = attrs.find('"', val_start + 1);
        if (val_end == std::string_view::npos) return {};
        return std::string(attrs.substr(val_start + 1, val_end - val_start - 1));
    }
    size_t val_end = attrs.find(',', val_start);
    return trim(attrs.substr(val_start, val_end == std::string_view::npos ? std::string_view::npos : val_end - val_start));
}

void parse_byterange(const std::string& val, int64_t& len, int64_t& offset, int64_t& last_end) {
    size_t at = val.find('@');
    if (at != std::string::npos) {
        len = std::strtoll(val.substr(0, at).c_str(), nullptr, 10);
        offset = std::strtoll(val.substr(at + 1).c_str(), nullptr, 10);
    } else {
        len = std::strtoll(val.c_str(), nullptr, 10);
        offset = last_end;
    }
    if (len >= 0 && offset >= 0) {
        last_end = offset + len;
    }
}

} // namespace

HlsPlaylist parse_hls_playlist(std::string_view playlist_text, std::string_view base_url) {
    HlsPlaylist pl;

    bool expect_variant_uri = false;
    bool expect_segment_uri = false;
    HlsVariant pending_variant;
    HlsSegment pending_segment;
    std::string current_key_method = "NONE";
    std::string current_key_uri;
    std::string current_key_iv;
    int64_t last_byterange_end = 0;
    int seg_index = 0;

    size_t pos = 0;
    while (pos < playlist_text.size()) {
        size_t nl = playlist_text.find('\n', pos);
        std::string_view raw = (nl == std::string_view::npos)
                                   ? playlist_text.substr(pos)
                                   : playlist_text.substr(pos, nl - pos);
        pos = (nl == std::string_view::npos) ? playlist_text.size() : nl + 1;

        std::string line = trim(raw);
        if (line.empty()) continue;

        if (line[0] == '#') {
            if (line.rfind("#EXT-X-STREAM-INF:", 0) == 0) {
                pl.is_master = true;
                std::string attrs = line.substr(18);
                pending_variant = HlsVariant{};
                std::string bw = get_attr(attrs, "BANDWIDTH");
                if (!bw.empty()) pending_variant.bandwidth = std::strtoll(bw.c_str(), nullptr, 10);
                pending_variant.resolution = get_attr(attrs, "RESOLUTION");
                pending_variant.codecs = get_attr(attrs, "CODECS");
                expect_variant_uri = true;
            } else if (line.rfind("#EXT-X-TARGETDURATION:", 0) == 0) {
                pl.target_duration_sec = std::strtod(line.substr(22).c_str(), nullptr);
            } else if (line.rfind("#EXT-X-MEDIA-SEQUENCE:", 0) == 0) {
                pl.media_sequence = std::strtoll(line.substr(22).c_str(), nullptr, 10);
            } else if (line.rfind("#EXT-X-ENDLIST", 0) == 0) {
                pl.is_vod = true;
            } else if (line.rfind("#EXT-X-MAP:", 0) == 0) {
                std::string uri = get_attr(line.substr(11), "URI");
                if (!uri.empty()) {
                    pl.init_map_uri = resolve_url(base_url, uri);
                }
            } else if (line.rfind("#EXT-X-KEY:", 0) == 0) {
                std::string attrs = line.substr(11);
                current_key_method = get_attr(attrs, "METHOD");
                if (current_key_method.empty()) current_key_method = "NONE";
                std::string uri = get_attr(attrs, "URI");
                current_key_uri = uri.empty() ? "" : resolve_url(base_url, uri);
                current_key_iv = get_attr(attrs, "IV");
            } else if (line.rfind("#EXTINF:", 0) == 0) {
                std::string rest = line.substr(8);
                size_t comma = rest.find(',');
                if (comma != std::string::npos) rest.resize(comma);
                pending_segment = HlsSegment{};
                pending_segment.duration_sec = std::strtod(rest.c_str(), nullptr);
                pending_segment.key_method = current_key_method;
                pending_segment.key_uri = current_key_uri;
                pending_segment.key_iv = current_key_iv;
                expect_segment_uri = true;
            } else if (line.rfind("#EXT-X-BYTERANGE:", 0) == 0 && expect_segment_uri) {
                parse_byterange(line.substr(17),
                                pending_segment.byte_range_length,
                                pending_segment.byte_range_offset,
                                last_byterange_end);
            }
        } else {
            if (expect_variant_uri) {
                pending_variant.uri = resolve_url(base_url, line);
                pl.variants.push_back(std::move(pending_variant));
                expect_variant_uri = false;
            } else if (expect_segment_uri) {
                pending_segment.index = seg_index++;
                pending_segment.uri = resolve_url(base_url, line);
                pl.segments.push_back(std::move(pending_segment));
                expect_segment_uri = false;
            }
        }
    }

    return pl;
}

std::string select_best_hls_variant(const HlsPlaylist& master_playlist) {
    if (master_playlist.variants.empty()) return {};
    const HlsVariant* best = &master_playlist.variants[0];
    for (const auto& v : master_playlist.variants) {
        if (v.bandwidth > best->bandwidth) best = &v;
    }
    return best->uri;
}

} // namespace neo

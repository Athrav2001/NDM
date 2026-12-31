#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace neo {

struct HlsVariant {
    std::string uri;
    int64_t bandwidth = 0;
    std::string resolution;
    std::string codecs;
};

struct HlsSegment {
    int index = 0;
    std::string uri;
    double duration_sec = 0.0;
    int64_t byte_range_length = -1;
    int64_t byte_range_offset = -1;
    std::string key_method = "NONE";
    std::string key_uri;
    std::string key_iv;
};

struct HlsPlaylist {
    bool is_master = false;
    bool is_vod = false;
    double target_duration_sec = 0.0;
    int64_t media_sequence = 0;
    std::string init_map_uri;        // #EXT-X-MAP:URI="..."
    std::vector<HlsVariant> variants;
    std::vector<HlsSegment> segments;
};

// Parses an HLS (.m3u8) master or media playlist and resolves relative URIs against `base_url`.
HlsPlaylist parse_hls_playlist(std::string_view playlist_text, std::string_view base_url);

// Picks the highest-bandwidth variant from a master playlist, or empty string if none.
std::string select_best_hls_variant(const HlsPlaylist& master_playlist);

} // namespace neo

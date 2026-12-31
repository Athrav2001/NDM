#include "neo/c_api.h"

#include "neo/adblock_engine.hpp"
#include "neo/filename_util.hpp"
#include "neo/hls_parser.hpp"
#include "neo/json.hpp"
#include "neo/sha256.hpp"
#include "neo/update_checker.hpp"

#include <cstdlib>
#include <cstring>
#include <string>

namespace {

neo::AdBlockEngine& global_adblock() {
    static neo::AdBlockEngine instance;
    return instance;
}

char* dup_cstr(const std::string& s) {
    char* out = static_cast<char*>(std::malloc(s.size() + 1));
    if (!out) return nullptr;
    std::memcpy(out, s.c_str(), s.size() + 1);
    return out;
}

const char* safe_str(const char* p) {
    return p ? p : "";
}

} // namespace

extern "C" {

NEO_API void neo_free_string(char* ptr) {
    std::free(ptr);
}

NEO_API void neo_adblock_clear(void) {
    global_adblock().clear();
}

NEO_API int32_t neo_adblock_load_rules_text(const char* rules_text) {
    return static_cast<int32_t>(global_adblock().load_rules_text(safe_str(rules_text)));
}

NEO_API int32_t neo_adblock_should_block(const char* url_or_host) {
    return global_adblock().should_block(safe_str(url_or_host)) ? 1 : 0;
}

NEO_API int64_t neo_adblock_blocked_count(void) {
    return static_cast<int64_t>(global_adblock().blocked_count());
}

NEO_API int64_t neo_adblock_exception_count(void) {
    return static_cast<int64_t>(global_adblock().exception_count());
}

NEO_API char* neo_sha256_string(const char* text) {
    return dup_cstr(neo::Sha256::hash_string(safe_str(text)));
}

NEO_API char* neo_sha256_file(const char* file_path) {
    std::string hex;
    if (!neo::Sha256::hash_file(safe_str(file_path), hex)) {
        return dup_cstr("");
    }
    return dup_cstr(hex);
}

NEO_API int32_t neo_sha256_verify_file(const char* file_path, const char* expected_hex) {
    return neo::Sha256::verify_file(safe_str(file_path), safe_str(expected_hex)) ? 1 : 0;
}

NEO_API char* neo_hls_parse_json(const char* playlist_text, const char* base_url) {
    neo::HlsPlaylist pl = neo::parse_hls_playlist(safe_str(playlist_text), safe_str(base_url));
    neo::JsonValue::Object root;
    root["is_master"] = pl.is_master;
    root["is_vod"] = pl.is_vod;
    root["target_duration_sec"] = pl.target_duration_sec;
    root["media_sequence"] = pl.media_sequence;
    root["init_map_uri"] = pl.init_map_uri;

    neo::JsonValue::Array vars;
    for (const auto& v : pl.variants) {
        neo::JsonValue::Object vo;
        vo["uri"] = v.uri;
        vo["bandwidth"] = v.bandwidth;
        vo["resolution"] = v.resolution;
        vo["codecs"] = v.codecs;
        vars.emplace_back(std::move(vo));
    }
    root["variants"] = neo::JsonValue(std::move(vars));

    neo::JsonValue::Array segs;
    for (const auto& s : pl.segments) {
        neo::JsonValue::Object so;
        so["index"] = s.index;
        so["uri"] = s.uri;
        so["duration_sec"] = s.duration_sec;
        so["byte_range_length"] = s.byte_range_length;
        so["byte_range_offset"] = s.byte_range_offset;
        so["key_method"] = s.key_method;
        so["key_uri"] = s.key_uri;
        segs.emplace_back(std::move(so));
    }
    root["segments"] = neo::JsonValue(std::move(segs));

    return dup_cstr(neo::JsonValue(std::move(root)).dump(false));
}

NEO_API char* neo_update_parse_release_json(const char* release_json,
                                            const char* current_version,
                                            const char* preferred_abi) {
    neo::UpdateInfo info = neo::parse_github_release_json(
        safe_str(release_json), safe_str(current_version), safe_str(preferred_abi));
    neo::JsonValue::Object root;
    root["available"] = info.available;
    root["current_version"] = info.current_version;
    root["latest_version"] = info.latest_version;
    root["release_name"] = info.release_name;
    root["body"] = info.body;
    root["apk_url"] = info.apk_url;
    root["apk_name"] = info.apk_name;
    root["sha256_url"] = info.sha256_url;
    return dup_cstr(neo::JsonValue(std::move(root)).dump(false));
}

NEO_API int32_t neo_compare_versions(const char* a, const char* b) {
    return static_cast<int32_t>(neo::compare_versions(safe_str(a), safe_str(b)));
}

NEO_API char* neo_filename_from_url(const char* url, const char* fallback) {
    return dup_cstr(neo::filename_from_url(safe_str(url), safe_str(fallback)));
}

NEO_API char* neo_sanitize_filename(const char* name, const char* fallback) {
    return dup_cstr(neo::sanitize_filename(safe_str(name), safe_str(fallback)));
}

NEO_API int32_t neo_is_hls_url(const char* url, const char* content_type) {
    return neo::is_hls_url(safe_str(url), safe_str(content_type)) ? 1 : 0;
}

NEO_API char* neo_extract_host(const char* url) {
    return dup_cstr(neo::extract_host(safe_str(url)));
}

} // extern "C"

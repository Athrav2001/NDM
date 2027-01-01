#include "ndm_core.hpp"
#include "ndm_engine.h"

#include <cstring>
#include <sstream>
#include <string>

namespace {

int32_t write_cstr(const std::string& s, char* out, size_t out_len) {
    if (!out || out_len == 0) return -1;
    if (s.size() + 1 > out_len) return -2;
    std::memcpy(out, s.c_str(), s.size() + 1);
    return 0;
}

} // namespace

extern "C" {

using namespace ndm::core;

NDM_API const char* ndm_engine_version(void) {
    return "NDM-C++20-3.0.0";
}

NDM_API int32_t ndm_split_to_ranges(
    int64_t total_size, int64_t min_part_size, int64_t max_part_count,
    int64_t* out_starts, int64_t* out_ends, int32_t max_out
) {
    if (total_size < 1 || min_part_size < 1 || max_part_count < 1 || !out_starts || !out_ends || max_out < 1) {
        return -1;
    }
    const auto ranges = split_to_ranges(total_size, min_part_size, max_part_count);
    if (static_cast<int32_t>(ranges.size()) > max_out) return -2;
    for (size_t i = 0; i < ranges.size(); ++i) {
        out_starts[i] = ranges[i].start;
        out_ends[i] = ranges[i].end;
    }
    return static_cast<int32_t>(ranges.size());
}

NDM_API int32_t ndm_split_part_midpoint(
    int64_t safe_zone, int64_t current_to, int64_t* out_reduced_to, int64_t* out_new_from
) {
    if (!out_reduced_to || !out_new_from) return 0;
    return split_part_midpoint(safe_zone, current_to, *out_reduced_to, *out_new_from) ? 1 : 0;
}

NDM_API int32_t ndm_parse_content_range(
    const char* header_value, int64_t* out_start, int64_t* out_end, int64_t* out_total
) {
    if (!header_value || !out_start || !out_end || !out_total) return -1;
    ContentRangeInfo info;
    if (!parse_content_range(header_value, info)) return -1;
    *out_start = info.start;
    *out_end = info.end;
    *out_total = info.total;
    return 0;
}

NDM_API int32_t ndm_validate_resume_metadata(
    const char* old_etag, const char* new_etag,
    const char* old_last_mod, const char* new_last_mod,
    int64_t old_size, int64_t new_size
) {
    return validate_resume_metadata(
        old_etag ? old_etag : "", new_etag ? new_etag : "",
        old_last_mod ? old_last_mod : "", new_last_mod ? new_last_mod : "",
        old_size, new_size
    ) ? 0 : 1;
}

NDM_API int32_t ndm_calc_retry_delay_ms(int32_t attempt_index, int32_t max_retries) {
    return calc_retry_delay_ms(attempt_index, max_retries);
}

NDM_API int64_t ndm_calc_eta_seconds(int64_t remaining_bytes, int64_t bytes_per_sec) {
    return calc_eta_seconds(remaining_bytes, bytes_per_sec);
}

NDM_API int32_t ndm_sanitize_filename(const char* raw_name, char* out_name, size_t out_len) {
    if (!raw_name) return -1;
    return write_cstr(sanitize_filename(raw_name), out_name, out_len);
}

NDM_API int32_t ndm_extract_filename_from_disposition(const char* disposition, char* out_name, size_t out_len) {
    if (!disposition) return -1;
    const std::string res = extract_filename_from_disposition(disposition);
    if (res.empty()) return 0;
    return write_cstr(res, out_name, out_len) == 0 ? 1 : -2;
}

NDM_API int32_t ndm_incomplete_part_filename(const char* filename, int64_t download_id, char* out_name, size_t out_len) {
    if (!filename) return -1;
    return write_cstr(incomplete_part_filename(filename, download_id), out_name, out_len);
}

NDM_API int32_t ndm_resolve_duplicate_path(const char* target_dir, const char* filename, int32_t strategy, char* out_path, size_t out_len) {
    if (!target_dir || !filename) return -1;
    const std::string res = resolve_duplicate_path(target_dir, filename, strategy);
    if (res.empty()) return 1; // Abort
    return write_cstr(res, out_path, out_len);
}

NDM_API int64_t ndm_get_free_disk_bytes(const char* dir_path) {
    return dir_path ? get_free_disk_bytes(dir_path) : -1;
}

NDM_API int32_t ndm_check_storage_space(int64_t required_bytes, int64_t free_bytes, int64_t safety_margin_bytes) {
    return check_storage_space(required_bytes, free_bytes, safety_margin_bytes) ? 1 : 0;
}

NDM_API int32_t ndm_preallocate_file(const char* file_path, int64_t size_bytes) {
    if (!file_path) return -1;
    return preallocate_file(file_path, size_bytes) ? 0 : -2;
}

NDM_API int32_t ndm_atomic_write_file(const char* dest_path, const uint8_t* content, size_t content_len) {
    if (!dest_path || (!content && content_len > 0)) return -1;
    const std::string data(reinterpret_cast<const char*>(content), content_len);
    return atomic_write_file(dest_path, data) ? 0 : -2;
}

NDM_API int32_t ndm_file_exists_on_disk(const char* file_path) {
    return file_path && file_exists_on_disk(file_path) ? 1 : 0;
}

NDM_API int64_t ndm_file_size_bytes(const char* file_path) {
    return file_path ? file_size_bytes(file_path) : -1;
}

NDM_API int64_t ndm_merge_segment_files(const char* dest_path, const char* part_paths_lines) {
    if (!dest_path || !part_paths_lines) return -1;
    std::vector<std::string> parts;
    std::istringstream iss(part_paths_lines);
    std::string line;
    while (std::getline(iss, line)) {
        const std::string t = trim(line);
        if (!t.empty()) parts.push_back(t);
    }
    return merge_segment_files(dest_path, parts);
}

NDM_API int32_t ndm_should_keep_alive_service(int32_t active_downloads, int32_t merging_count, int32_t ytdlp_extracting) {
    return should_keep_alive_service(active_downloads, merging_count, ytdlp_extracting) ? 1 : 0;
}

NDM_API int32_t ndm_default_categories_tsv(const char* base_dir, char* out_buf, size_t out_len) {
    if (!base_dir) return -1;
    return write_cstr(default_categories_tsv(base_dir), out_buf, out_len) == 0 ? 6 : -2;
}

NDM_API int32_t ndm_match_category_ext(const char* filename, const char* url, const char* ext_map_lines, char* out_name, size_t out_len) {
    if (!ext_map_lines) return -1;
    const std::string res = match_category_ext(filename ? filename : "", url ? url : "", ext_map_lines);
    if (res.empty()) return 0;
    return write_cstr(res, out_name, out_len) == 0 ? 1 : -2;
}

NDM_API int32_t ndm_wildcard_match(const char* text, const char* pattern) {
    if (!text || !pattern) return 0;
    return wildcard_match(text, pattern) ? 1 : 0;
}

NDM_API int32_t ndm_parse_hls_playlist(const char* playlist_text, const char* base_url, char* out_buf, size_t out_len) {
    if (!playlist_text || !base_url) return -1;
    HlsPlaylist pl;
    if (!parse_hls_playlist(playlist_text, base_url, pl)) return -1;
    return write_cstr(format_hls_playlist_tsv(pl), out_buf, out_len);
}

NDM_API int64_t ndm_aes128_cbc_decrypt(const uint8_t* data, size_t data_len, const uint8_t key[16], const uint8_t iv[16], uint8_t* out_data, int32_t unpad_pkcs7) {
    return aes128_cbc_decrypt(data, data_len, key, iv, out_data, unpad_pkcs7 != 0);
}

NDM_API int64_t ndm_aes128_cbc_decrypt_file(const char* in_path, const char* out_path, const uint8_t key[16], const uint8_t iv[16]) {
    if (!in_path || !out_path || !key || !iv) return -1;
    return aes128_cbc_decrypt_file(in_path, out_path, key, iv);
}

NDM_API int32_t ndm_is_valid_url(const char* url) {
    return url && is_valid_url(url) ? 1 : 0;
}

NDM_API int32_t ndm_extract_urls(const char* text, char* out_buf, size_t out_len) {
    if (!text) return -1;
    const auto urls = extract_urls(text);
    std::string joined;
    for (size_t i = 0; i < urls.size(); ++i) {
        if (i > 0) joined.push_back('\n');
        joined += urls[i];
    }
    if (write_cstr(joined, out_buf, out_len) != 0) return -2;
    return static_cast<int32_t>(urls.size());
}

NDM_API int32_t ndm_parse_curl(const char* curl_cmd, char* out_buf, size_t out_len) {
    if (!curl_cmd) return -1;
    CurlCredentials c;
    if (!parse_curl(curl_cmd, c)) return 0;
    std::ostringstream oss;
    oss << "URL\t" << c.url;
    for (const auto& [k, v] : c.headers) oss << "\nHEADER\t" << k << "\t" << v;
    if (!c.user.empty()) oss << "\nUSER\t" << c.user;
    if (!c.pass.empty()) oss << "\nPASS\t" << c.pass;
    return write_cstr(oss.str(), out_buf, out_len) == 0 ? 1 : -2;
}

NDM_API int32_t ndm_generate_curl(const char* url, const char* headers_lines, const char* user, const char* pass, char* out_buf, size_t out_len) {
    if (!url) return -1;
    const HeaderMap hdrs = headers_lines ? parse_header_lines(headers_lines) : HeaderMap{};
    return write_cstr(generate_curl(url, hdrs, user ? user : "", pass ? pass : ""), out_buf, out_len);
}

NDM_API int32_t ndm_expand_batch_wildcard(const char* template_url, int32_t from_val, int32_t to_val, int32_t len_mode, int32_t custom_len, char* out_buf, size_t out_len) {
    if (!template_url) return -1;
    const auto list = expand_batch_wildcard(template_url, from_val, to_val, len_mode, custom_len);
    std::string joined;
    for (size_t i = 0; i < list.size(); ++i) {
        if (i > 0) joined.push_back('\n');
        joined += list[i];
    }
    if (write_cstr(joined, out_buf, out_len) != 0) return -2;
    return static_cast<int32_t>(list.size());
}

NDM_API void ndm_adblock_clear_rules(void) {
    adblock_clear_rules();
}

NDM_API int32_t ndm_adblock_load_rules(const char* rules_text) {
    return rules_text ? adblock_load_rules(rules_text) : 0;
}

NDM_API int32_t ndm_adblock_append_rules(const char* rules_text) {
    return rules_text ? adblock_append_rules(rules_text) : 0;
}

NDM_API int32_t ndm_adblock_rule_count(void) {
    return adblock_rule_count();
}

NDM_API int32_t ndm_adblock_should_block(const char* url) {
    return url && adblock_should_block(url) ? 1 : 0;
}

NDM_API int32_t ndm_adblock_should_block_ex(const char* request_url, const char* page_url, int32_t is_main_frame) {
    if (!request_url) return 0;
    return adblock_should_block_ex(request_url, page_url ? page_url : "", is_main_frame != 0) ? 1 : 0;
}

NDM_API int32_t ndm_resolve_browser_input(const char* input, int32_t engine_id, char* out_url, size_t out_len) {
    if (!input) return -1;
    return write_cstr(resolve_browser_input(input, engine_id), out_url, out_len);
}

NDM_API int32_t ndm_classify_media_url(const char* url, char* out_buf, size_t out_len) {
    if (!url) return -1;
    ClassifiedMedia m;
    if (!classify_media_url(url, m)) return 0;
    std::ostringstream oss;
    oss << m.group << '\t' << m.format << '\t' << m.title << '\t'
        << (m.has_video ? 1 : 0) << '\t' << (m.has_audio ? 1 : 0) << '\t' << (m.auto_merge ? 1 : 0);
    return write_cstr(oss.str(), out_buf, out_len) == 0 ? 1 : -2;
}

NDM_API int32_t ndm_extract_media_quality(const char* url, char* out_buf, size_t out_len) {
    if (!url) return -1;
    std::string q;
    if (!extract_media_quality(url, q)) return 0;
    return write_cstr(q, out_buf, out_len) == 0 ? 1 : -2;
}

NDM_API int32_t ndm_favicon_url_for_page(const char* page_url, char* out_url, size_t out_len) {
    if (!page_url) return -1;
    const std::string res = favicon_url_for_page(page_url);
    if (res.empty()) return -2;
    return write_cstr(res, out_url, out_len);
}

NDM_API int32_t ndm_should_fallback_to_ytdlp(const char* url, int32_t http_status, const char* content_type) {
    if (!url) return 0;
    return should_fallback_to_ytdlp(url, http_status, content_type ? content_type : "") ? 1 : 0;
}

} // extern "C"

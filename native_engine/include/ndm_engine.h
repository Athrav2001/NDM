#ifndef NDM_ENGINE_H
#define NDM_ENGINE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#define NDM_API __declspec(dllexport)
#else
#define NDM_API __attribute__((visibility("default")))
#endif

// ---- Engine Version ----
NDM_API const char* ndm_engine_version(void);

// ---- Native DownloadManager Runtime (Zero Queue / PerHost / Proxy / Checksum / Sort) ----
// Event kinds: 0 added, 1 started, 2 paused, 3 resumed, 4 progress, 5 completed, 6 failed, 7 removed.
typedef void (*ndm_manager_event_callback)(
    int32_t event_kind,
    int64_t id,
    int32_t status,
    int64_t downloaded,
    int64_t total,
    int32_t has_error,
    void* user_data
);

NDM_API int32_t ndm_manager_init(const char* storage_dir);
NDM_API int32_t ndm_manager_recover(void);
NDM_API int32_t ndm_manager_has_recoverable_records(const char* storage_dir);
NDM_API void ndm_manager_shutdown(void);

NDM_API int64_t ndm_manager_add_http(
    const char* url,
    const char* page,
    const char* folder,
    const char* name,
    const char* headers_lines,
    const char* username,
    const char* password,
    const char* user_agent,
    int32_t thread_count,
    int64_t speed_limit_bps,
    int32_t retry_count
);

NDM_API int64_t ndm_manager_add_hls(
    const char* url,
    const char* page,
    const char* folder,
    const char* name,
    const char* headers_lines,
    const char* user_agent,
    int32_t remux_to_mp4
);

NDM_API int32_t ndm_manager_set_paired_audio(
    int64_t id,
    const char* audio_url,
    const char* audio_ext,
    const char* audio_headers_lines
);

NDM_API int32_t ndm_manager_start(int64_t id);
NDM_API int32_t ndm_manager_pause(int64_t id);
NDM_API int32_t ndm_manager_resume(int64_t id);
NDM_API int32_t ndm_manager_cancel(int64_t id);
NDM_API int32_t ndm_manager_remove(int64_t id, int32_t remove_output);
NDM_API void ndm_manager_set_global_speed_limit(int64_t bps);
NDM_API int64_t ndm_manager_get_items_json(char* out_json, size_t capacity);
NDM_API void ndm_manager_set_event_callback(ndm_manager_event_callback callback, void* user_data);

// ---- Core HTTP / Range / Resume / Storage Helpers ----
NDM_API int32_t ndm_split_to_ranges(
    int64_t total_size,
    int64_t min_part_size,
    int64_t max_part_count,
    int64_t* out_starts,
    int64_t* out_ends,
    int32_t max_out
);

NDM_API int32_t ndm_split_part_midpoint(
    int64_t safe_zone,
    int64_t current_to,
    int64_t* out_reduced_to,
    int64_t* out_new_from
);

NDM_API int32_t ndm_parse_content_range(
    const char* header_value,
    int64_t* out_start,
    int64_t* out_end,
    int64_t* out_total
);

NDM_API int32_t ndm_validate_resume_metadata(
    const char* old_etag,
    const char* new_etag,
    const char* old_last_mod,
    const char* new_last_mod,
    int64_t old_size,
    int64_t new_size
);

NDM_API int32_t ndm_calc_retry_delay_ms(int32_t attempt_index, int32_t max_retries);
NDM_API int64_t ndm_calc_eta_seconds(int64_t remaining_bytes, int64_t bytes_per_sec);

NDM_API int32_t ndm_sanitize_filename(const char* raw_name, char* out_name, size_t out_len);
NDM_API int32_t ndm_extract_filename_from_disposition(const char* disposition, char* out_name, size_t out_len);
NDM_API int32_t ndm_incomplete_part_filename(const char* filename, int64_t download_id, char* out_name, size_t out_len);
NDM_API int32_t ndm_resolve_duplicate_path(const char* target_dir, const char* filename, int32_t strategy, char* out_path, size_t out_len);

NDM_API int64_t ndm_get_free_disk_bytes(const char* dir_path);
NDM_API int32_t ndm_check_storage_space(int64_t required_bytes, int64_t free_bytes, int64_t safety_margin_bytes);
NDM_API int32_t ndm_preallocate_file(const char* file_path, int64_t size_bytes);
NDM_API int32_t ndm_atomic_write_file(const char* dest_path, const uint8_t* content, size_t content_len);
NDM_API int32_t ndm_file_exists_on_disk(const char* file_path);
NDM_API int64_t ndm_file_size_bytes(const char* file_path);
NDM_API int64_t ndm_merge_segment_files(const char* dest_path, const char* part_paths_lines);

NDM_API int32_t ndm_should_keep_alive_service(int32_t active_downloads, int32_t merging_count, int32_t ytdlp_extracting);
NDM_API int32_t ndm_default_categories_tsv(const char* base_dir, char* out_buf, size_t out_len);
NDM_API int32_t ndm_match_category_ext(const char* filename, const char* url, const char* ext_map_lines, char* out_name, size_t out_len);
NDM_API int32_t ndm_wildcard_match(const char* text, const char* pattern);

// ---- HLS & AES-128-CBC ----
NDM_API int32_t ndm_parse_hls_playlist(const char* playlist_text, const char* base_url, char* out_buf, size_t out_len);
NDM_API int64_t ndm_aes128_cbc_decrypt(const uint8_t* data, size_t data_len, const uint8_t key[16], const uint8_t iv[16], uint8_t* out_data, int32_t unpad_pkcs7);
NDM_API int64_t ndm_aes128_cbc_decrypt_file(const char* in_path, const char* out_path, const uint8_t key[16], const uint8_t iv[16]);

// ---- Extractors (URL / cURL / Batch Wildcard) ----
NDM_API int32_t ndm_is_valid_url(const char* url);
NDM_API int32_t ndm_extract_urls(const char* text, char* out_buf, size_t out_len);
NDM_API int32_t ndm_parse_curl(const char* curl_cmd, char* out_buf, size_t out_len);
NDM_API int32_t ndm_generate_curl(const char* url, const char* headers_lines, const char* user, const char* pass, char* out_buf, size_t out_len);
NDM_API int32_t ndm_expand_batch_wildcard(const char* template_url, int32_t from_val, int32_t to_val, int32_t len_mode, int32_t custom_len, char* out_buf, size_t out_len);

// ---- Browser Core (AdBlock Ex / URL Resolver / Grabber Classifier / yt-dlp Fallback) ----
NDM_API void ndm_adblock_clear_rules(void);
NDM_API int32_t ndm_adblock_load_rules(const char* rules_text);
NDM_API int32_t ndm_adblock_append_rules(const char* rules_text);
NDM_API int32_t ndm_adblock_rule_count(void);
NDM_API int32_t ndm_adblock_should_block(const char* url);
NDM_API int32_t ndm_adblock_should_block_ex(const char* request_url, const char* page_url, int32_t is_main_frame);
NDM_API int32_t ndm_resolve_browser_input(const char* input, int32_t engine_id, char* out_url, size_t out_len);
NDM_API int32_t ndm_classify_media_url(const char* url, char* out_buf, size_t out_len);
NDM_API int32_t ndm_extract_media_quality(const char* url, char* out_buf, size_t out_len);
NDM_API int32_t ndm_favicon_url_for_page(const char* page_url, char* out_url, size_t out_len);
NDM_API int32_t ndm_should_fallback_to_ytdlp(const char* url, int32_t http_status, const char* content_type);

#ifdef __cplusplus
}
#endif

#endif // NDM_ENGINE_H

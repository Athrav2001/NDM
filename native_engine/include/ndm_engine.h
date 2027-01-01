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

// Returns static engine version string, e.g. "NDM-C++20-2.1.0".
NDM_API const char* ndm_engine_version(void);

// Computes streaming checksum of a file on disk.
// algorithm: "MD5", "SHA-1", "SHA-256", or "SHA-512".
// Returns 0 on success, negative error code on failure.
NDM_API int32_t ndm_verify_file_checksum(
    const char* file_path,
    const char* algorithm,
    char* out_hex,
    size_t out_len
);

// Expands a wildcard '*' batch template across [from_val, to_val] (max 1000).
// len_mode: 0=Auto, 1=Unspecified, 2=Custom (uses custom_len 1..10).
// Writes newline-separated URLs to out_buf. Returns count >= 0, or negative on error.
NDM_API int32_t ndm_expand_batch_wildcard(
    const char* template_url,
    int32_t from_val,
    int32_t to_val,
    int32_t len_mode,
    int32_t custom_len,
    char* out_buf,
    size_t out_len
);

// Resolves duplicate filename in target_dir.
// strategy: 0=AddNumbered, 1=Override, 2=Abort.
// Writes resolved full path to out_path. Returns 0 on success, 1 on abort, <0 on error.
NDM_API int32_t ndm_resolve_duplicate_path(
    const char* target_dir,
    const char* filename,
    int32_t strategy,
    char* out_path,
    size_t out_len
);

// Case-insensitive wildcard matcher supporting '*' and '?'.
// Returns 1 if matched, 0 otherwise.
NDM_API int32_t ndm_wildcard_match(const char* text, const char* pattern);

// Matches filename/URL against `Category=ext1 ext2 *pattern*` lines.
// Returns 1 if matched (writes category name to out_name), 0 if no match.
NDM_API int32_t ndm_match_category_ext(
    const char* filename,
    const char* url,
    const char* ext_map_lines,
    char* out_name,
    size_t out_len
);

// Classifies a sniffed URL into grabber metadata.
// Writes "<group>\t<format>\t<title>\t<hasVideo>\t<hasAudio>\t<autoMerge>" into out_buf.
// Returns 1 if valid downloadable media/file, 0 if ignored (ad/asset/webpage), <0 on error.
NDM_API int32_t ndm_classify_media_url(
    const char* url,
    char* out_buf,
    size_t out_len
);

// Parses an HLS (.m3u8) master or media playlist and resolves relative URLs against base_url.
// Output lines (tab-separated):
//   Master:
//     TYPE\tMASTER
//     VARIANT\t<resolution>\t<bandwidth>\t<codecs>\t<url>
//     AUDIO\t<name>\t<lang>\t<url>
//   Media:
//     TYPE\tMEDIA\t<duration_sec>\t<encrypted:0|1>
//     INIT\t<url>
//     SEG\t<url>
// Returns 0 on success, negative on invalid/buffer-too-small.
NDM_API int32_t ndm_parse_hls_playlist(
    const char* playlist_text,
    const char* base_url,
    char* out_buf,
    size_t out_len
);

// AdBlock fast host/pattern matcher core (supports ||domain^, @@||allow^, hosts, substrings).
NDM_API void ndm_adblock_clear_rules(void);
NDM_API int32_t ndm_adblock_load_rules(const char* rules_text);
NDM_API int32_t ndm_adblock_append_rules(const char* rules_text);
NDM_API int32_t ndm_adblock_rule_count(void);
// Returns 1 if URL should be blocked, 0 otherwise.
NDM_API int32_t ndm_adblock_should_block(const char* url);

// --- OG Core Utility Ports (v2.2) ---

// Exact port of OG SplitToRange.kt. Writes contiguous [start, end] inclusive byte ranges.
// Returns number of ranges written (>= 1), or negative on invalid args / buffer too small.
NDM_API int32_t ndm_split_to_ranges(
    int64_t total_size,
    int64_t min_part_size,
    int64_t max_part_count,
    int64_t* out_starts,
    int64_t* out_ends,
    int32_t max_out
);

// Exact port of OG PartSplitSupport.kt (SAFE_ZONE_SIZE = 128 * 8192).
// Returns 1 if split succeeded (writing reduced_to and new_from), 0 if not worth splitting.
NDM_API int32_t ndm_split_part_midpoint(
    int64_t safe_zone,
    int64_t current_to,
    int64_t* out_reduced_to,
    int64_t* out_new_from
);

// Exact port of OG IncompleteFileUtil.kt (UTF-8 255-byte safe .dl-<id>.ndm.part suffix).
// Returns 0 on success, negative on error.
NDM_API int32_t ndm_incomplete_part_filename(
    const char* filename,
    int64_t download_id,
    char* out_name,
    size_t out_len
);

// Exact port of OG RangeHeaderExtractor.kt.
// Parses "bytes start-end/total" (or without "bytes ", or with '*').
// Unknown fields are set to -1. Returns 0 on success, negative if invalid.
NDM_API int32_t ndm_parse_content_range(
    const char* header_value,
    int64_t* out_start,
    int64_t* out_end,
    int64_t* out_total
);

// Exact port of OG FilenameFixer.kt (strips path separators, control chars, caps UTF-8 bytes).
// Returns 0 on success, negative on error.
NDM_API int32_t ndm_sanitize_filename(
    const char* raw_name,
    char* out_name,
    size_t out_len
);

// Parses Content-Disposition (RFC 5987 filename*=UTF-8''... and filename="..."/token) and sanitizes.
// Returns 1 if extracted, 0 if absent, negative on error.
NDM_API int32_t ndm_extract_filename_from_disposition(
    const char* disposition,
    char* out_name,
    size_t out_len
);

// Validates http://, https://, ftp://, file:// URL with host. Returns 1 if valid, 0 otherwise.
NDM_API int32_t ndm_is_valid_url(const char* url);

// Exact port of OG StringUrlExtractor (line-by-line first, regex fallback, deduplicated).
// Writes newline-separated URLs. Returns count >= 0, negative on error.
NDM_API int32_t ndm_extract_urls(
    const char* text,
    char* out_buf,
    size_t out_len
);

// Exact port of OG DownloadCredentialsFromCurl.extract.
// Output lines:
//   URL\t<url>
//   HEADER\t<key>\t<value>
//   USER\t<username>
//   PASS\t<password>
// Returns 1 if URL found, 0 if not, negative on error.
NDM_API int32_t ndm_parse_curl(
    const char* curl_cmd,
    char* out_buf,
    size_t out_len
);

// Exact port of OG DownloadCredentialsFromCurl.generateCurlCommands with POSIX single-quote escaping.
// headers_lines: newline-separated "Key: Value" lines (may be empty/null).
// Returns 0 on success, negative on error.
NDM_API int32_t ndm_generate_curl(
    const char* url,
    const char* headers_lines,
    const char* user,
    const char* pass,
    char* out_buf,
    size_t out_len
);

// Exact port of OG ProxyManager.shouldUseProxyFor using wildcard match on newline-separated patterns.
// Returns 1 if proxy should be used, 0 if excluded (direct).
NDM_API int32_t ndm_should_use_proxy(
    const char* url,
    const char* exclude_patterns_lines
);

// Native buffered (256 KiB) sequential merge of part files into dest_path.
// part_paths_lines: newline-separated absolute paths of part files in order.
// Returns total bytes written >= 0, or negative error code.
NDM_API int64_t ndm_merge_segment_files(
    const char* dest_path,
    const char* part_paths_lines
);

// Calculates ETA in seconds from remaining bytes and speed (bytes/sec). Returns -1 if unknown/stalled.
NDM_API int64_t ndm_calc_eta_seconds(
    int64_t remaining_bytes,
    int64_t bytes_per_sec
);

// Exact OG DefaultCategories.kt extension table.
// Output lines: "<Name>\t<base_dir>/<Name>\t<ext1 ext2 ...>"
// Returns count (6) on success, negative on error.
NDM_API int32_t ndm_default_categories_tsv(
    const char* base_dir,
    char* out_buf,
    size_t out_len
);

// AES-128-CBC decryption (zero-dependency, PKCS#7 optional) for HLS #EXT-X-KEY:METHOD=AES-128.
// Returns plaintext byte length >= 0, or negative error code.
NDM_API int64_t ndm_aes128_cbc_decrypt(
    const uint8_t* data,
    size_t data_len,
    const uint8_t key[16],
    const uint8_t iv[16],
    uint8_t* out_data,
    int32_t unpad_pkcs7
);

// Decrypts an encrypted HLS segment file to out_path using AES-128-CBC with PKCS#7 unpadding.
NDM_API int64_t ndm_aes128_cbc_decrypt_file(
    const char* in_path,
    const char* out_path,
    const uint8_t key[16],
    const uint8_t iv[16]
);

// --- OG Parity Engine APIs (v2.3) ---

// Exact port of OG AdBlocker.kt (first-party allow, parent-domain walk, static asset skip, 3rd-party URL markers).
// Returns 1 if request_url should be blocked, 0 otherwise.
NDM_API int32_t ndm_adblock_should_block_ex(
    const char* request_url,
    const char* page_url,
    int32_t is_main_frame
);

// Exact port of OG NeoBrowserUrlResolver.kt + NeoSearchEngine.kt.
// engine_id: 0=DuckDuckGo, 1=Google, 2=Brave, 3=Bing, 4=Startpage.
NDM_API int32_t ndm_resolve_browser_input(
    const char* input,
    int32_t engine_id,
    char* out_url,
    size_t out_len
);

// Extracts media quality label (e.g. "2160p", "1080p", "720p", "320kbps") from URL/path.
// Returns 1 if detected, 0 otherwise.
NDM_API int32_t ndm_extract_media_quality(
    const char* url,
    char* out_buf,
    size_t out_len
);

// Exact port of OG FileChangedException resume validation.
// Returns 0 if safe to resume, 1 if remote file changed (must restart).
NDM_API int32_t ndm_validate_resume_metadata(
    const char* old_etag,
    const char* new_etag,
    const char* old_last_mod,
    const char* new_last_mod,
    int64_t old_size,
    int64_t new_size
);

// Native POSIX statvfs() free disk space in bytes for dir_path. Returns -1 on error.
NDM_API int64_t ndm_get_free_disk_bytes(const char* dir_path);

// Exact port of OG NoSpaceInStorageException check.
// Returns 1 if free_bytes >= required_bytes + safety_margin_bytes, 0 otherwise.
NDM_API int32_t ndm_check_storage_space(
    int64_t required_bytes,
    int64_t free_bytes,
    int64_t safety_margin_bytes
);

// Exponential backoff retry delay in ms for OG PartTooManyErrorException / auto-retry.
// Returns delay_ms >= 0, or -1 if attempt_index >= max_retries.
NDM_API int32_t ndm_calc_retry_delay_ms(
    int32_t attempt_index,
    int32_t max_retries
);

// Exact port of OG AndroidYtDlpFallbackHandler check.
// Returns 1 if HTTP download failure should automatically fall back to yt-dlp.
NDM_API int32_t ndm_should_fallback_to_ytdlp(
    const char* url,
    int32_t http_status,
    const char* content_type
);

// Exact port of OG SparseFile.kt / EmptyFileCreator.kt pre-allocation.
// Returns 0 on success, negative on error.
NDM_API int32_t ndm_preallocate_file(
    const char* file_path,
    int64_t size_bytes
);

// Exact port of OG TransactionalFileSaver.kt (write .tmp -> fsync -> atomic rename).
// Returns 0 on success, negative on error.
NDM_API int32_t ndm_atomic_write_file(
    const char* dest_path,
    const uint8_t* content,
    size_t content_len
);

// Reads a file into caller-owned memory. A null output with zero capacity
// returns the required byte count; otherwise returns bytes read or a negative
// error code. Files larger than 64 MiB are rejected.
NDM_API int64_t ndm_read_file(
    const char* file_path,
    uint8_t* out_content,
    size_t out_capacity
);

// Appends bytes to a file and fsyncs the result. Returns 0 on success.
NDM_API int32_t ndm_append_file(
    const char* file_path,
    const uint8_t* content,
    size_t content_len
);

// Removes a regular file. Returns 0 on success, negative on failure.
NDM_API int32_t ndm_delete_file(const char* file_path);

// Global download concurrency scheduler. Returns 1 for active, 0 for pending.
NDM_API int32_t ndm_scheduler_start(int64_t download_id, int32_t max_active);
// Releases an active slot and promotes the oldest pending id, or returns -1.
NDM_API int64_t ndm_scheduler_finish(int64_t download_id);
// Cancels active or pending work and optionally returns the promoted id.
NDM_API int32_t ndm_scheduler_cancel(int64_t download_id, int64_t* promoted_id);
NDM_API int32_t ndm_scheduler_is_active(int64_t download_id);
NDM_API int32_t ndm_scheduler_active_count(void);
NDM_API int32_t ndm_scheduler_clear_pending(void);
// Shared per-download leaky-bucket pacing. Returns required sleep time in ms.
NDM_API int32_t ndm_speed_limit_delay_ms(int64_t download_id, int64_t chunk_bytes, int64_t limit_bps);
NDM_API void ndm_speed_limit_reset(int64_t download_id);
NDM_API int32_t ndm_retry_next_delay_ms(int64_t download_id, int32_t max_retries);
NDM_API void ndm_retry_reset(int64_t download_id);
NDM_API int64_t ndm_effective_speed_limit_bps(int32_t item_limit_kb, int32_t global_limit_kb);
// Native per-queue scheduling primitives. Queue 0 is the default queue.
NDM_API int32_t ndm_queue_add(int64_t queue_id, int64_t download_id);
NDM_API int32_t ndm_queue_remove(int64_t queue_id, int64_t download_id);
NDM_API int32_t ndm_queue_move(int64_t queue_id, int64_t download_id, int32_t offset);
NDM_API int64_t ndm_queue_start_next(int64_t queue_id, int32_t max_active);
NDM_API int32_t ndm_queue_finish(int64_t queue_id, int64_t download_id);
NDM_API int32_t ndm_queue_set_running(int64_t queue_id, int32_t running);
NDM_API int32_t ndm_queue_active_count(int64_t queue_id);
NDM_API int32_t ndm_queue_item_count(int64_t queue_id);
NDM_API int32_t ndm_queue_save_snapshot(const char* path, int64_t queue_id, int32_t max_active, int32_t running, const int64_t* ids, int32_t count);
NDM_API int32_t ndm_queue_load_snapshot(const char* path, int64_t* queue_id, int32_t* max_active, int32_t* running, int64_t* ids, int32_t capacity);
// days_mask uses Monday as bit 0 through Sunday as bit 6; returns the next
// local-time occurrence as epoch milliseconds, or a negative error.
NDM_API int64_t ndm_schedule_next_epoch_ms(int64_t now_epoch_ms, int32_t days_mask, int32_t hour, int32_t minute);
NDM_API int64_t ndm_part_remaining_safe(int64_t current, int64_t safe_zone);
NDM_API int32_t ndm_part_extend_safe_zone(int64_t current, int64_t part_to, int32_t blind_part, int64_t safe_zone, int64_t* out_safe_zone);
NDM_API int32_t ndm_calc_percent(int64_t proceeded, int64_t content_length);
NDM_API int64_t ndm_parse_last_modified_ms(const char* header_value);
NDM_API int32_t ndm_replace_extension(const char* filename, const char* extension, int32_t append_if_missing, char* out, size_t out_capacity);
// OG PartDownloader policy: 0=no retry, 1=retry, 2=critical stop. error_kind 1=cancellation, 2=critical validation, 3=noncritical validation, 4=HTTP response, 5=other.
NDM_API int32_t ndm_part_retry_action(int32_t error_kind, int32_t http_code, int32_t tries, int32_t max_tries);
NDM_API int32_t ndm_part_validate_response(int32_t strict_mode, int64_t expected_length, int64_t actual_length, int32_t has_content_range, int64_t range_start, int64_t requested_start);
NDM_API int64_t ndm_googlevideo_chunk_end(const char* url, int64_t current, int64_t part_to, int32_t blind_part);
NDM_API int32_t ndm_exception_describe(int32_t kind, int64_t first_number, int64_t second_number, int32_t http_code, const char* first_text, const char* second_text, char* message, size_t message_capacity, int32_t* critical);
NDM_API int32_t ndm_path_is_duplicate(const char* target_path, const char* folder, const char* filename);
NDM_API int32_t ndm_duplicate_strategy_or_default(int32_t strategy);
NDM_API int32_t ndm_create_sparse_file(const char* path);
NDM_API int32_t ndm_can_create_sparse_file(const char* path);
NDM_API int32_t ndm_get_extension(const char* filename, char* out, size_t capacity);
NDM_API int32_t ndm_numbered_candidate(const char* path, int64_t index, char* out, size_t capacity);
NDM_API int64_t ndm_disk_remaining_bytes(const char* path);
NDM_API int32_t ndm_swap_i64(int64_t* values, int32_t count, int32_t first, int32_t second);
NDM_API int64_t ndm_interval_next_deadline_ms(int64_t now_ms, int64_t interval_ms);
NDM_API int32_t ndm_keyed_lock_acquire(const char* key);
NDM_API int32_t ndm_keyed_lock_release(const char* key);
NDM_API int32_t ndm_log_message(int32_t level, const char* tag, const char* message);
// ExceptionUtils categories: 0=ordinary, 1=cancellation, 2=interrupted IO, 3=network, 4=response error.
NDM_API int32_t ndm_classify_exception(int32_t source_kind, int32_t http_code);
NDM_API int32_t ndm_http_response_info(int32_t status_code, const char* request_url, const char* response_headers_lines, int32_t* is_success, int64_t* content_length, int64_t* total_length, int32_t* resume_support, int32_t* requires_auth, int32_t* require_basic_auth, int32_t* is_web_page, char* filename, size_t filename_capacity);
NDM_API int32_t ndm_dest_writer_open(const char* path, int64_t seek_position, int32_t truncate_file, int64_t* out_handle);
NDM_API int64_t ndm_dest_writer_write(int64_t handle, const uint8_t* bytes, size_t length);
NDM_API int32_t ndm_dest_writer_flush(int64_t handle);
NDM_API int32_t ndm_dest_writer_close(int64_t handle);
// Android HTTP transport adapter. Writes response bytes to dest_path and
// returns 0 on transport success; HTTP status and byte count are out params.
NDM_API int32_t ndm_http_get_to_file(
    int64_t download_id,
    const char* url,
    const char* headers_lines,
    const char* dest_path,
    int64_t range_start,
    int64_t range_end,
    int64_t speed_limit_bps,
    int32_t append,
    int32_t* http_status,
    int64_t* bytes_written
);
typedef void (*ndm_http_progress_callback)(int64_t download_id, int64_t bytes_received,
    int64_t content_length, void* user_data);
NDM_API void ndm_http_set_progress_callback(ndm_http_progress_callback callback, void* user_data);
NDM_API void ndm_http_cancel(int64_t download_id);
NDM_API int64_t ndm_file_size_bytes(const char* file_path);

// Fast POSIX stat() regular file existence check (OG RemovedDownloadsFromDiskTracker.kt).
// Returns 1 if file exists, 0 otherwise.
NDM_API int32_t ndm_file_exists_on_disk(const char* file_path);

// Exact port of OG KeepAliveServiceReason.kt check.
// Returns 1 if foreground service must stay alive, 0 otherwise.
NDM_API int32_t ndm_should_keep_alive_service(
    int32_t active_downloads,
    int32_t merging_count,
    int32_t ytdlp_extracting
);

// Computes <origin>/favicon.ico for OG BookmarkFavicon.kt.
// Returns 0 on success, negative on invalid URL.
NDM_API int32_t ndm_favicon_url_for_page(
    const char* page_url,
    char* out_url,
    size_t out_len
);

// V4 category and per-host C bridge. JSON functions validate and atomically
// persist the same category record format used by CategoryFileStorage.
NDM_API int32_t ndm_categories_validate_json(const char* categories_json);
NDM_API int32_t ndm_categories_write_json(const char* path, const char* categories_json);
NDM_API int32_t ndm_categories_read_json(const char* path, char* out_json, size_t out_capacity);
NDM_API int32_t ndm_category_accepts(const char* filename, const char* url,
    const char* file_types_lines, const char* url_patterns_lines);
// Returns the matching settings line index (literal patterns rank first), -1 if none.
NDM_API int32_t ndm_per_host_settings_match(const char* host, const char* host_patterns_lines);

typedef void (*ndm_completion_callback)(int32_t event_kind, int64_t object_id, void* user_data);
// event_kind 1=download complete, 2=queue empty, 3=queue end time reached.
NDM_API void ndm_set_completion_callback(ndm_completion_callback callback, void* user_data);
NDM_API void ndm_dispatch_completion_event(int32_t event_kind, int64_t object_id);

// Native DownloadManager runtime. Item/event strings are UTF-8. JSON APIs
// return required bytes (including the trailing NUL); a null/zero output is a
// size query. Event kinds: 0 added, 1 started, 2 paused, 3 resumed,
// 4 progress, 5 completed, 6 failed, 7 removed.
typedef void (*ndm_manager_event_callback)(int32_t event_kind, int64_t id,
    int32_t status, int64_t downloaded, int64_t total, int32_t has_error,
    void* user_data);
NDM_API int32_t ndm_manager_init(const char* storage_dir);
NDM_API int32_t ndm_manager_recover(void);
NDM_API int32_t ndm_manager_has_recoverable_records(const char* storage_dir);
NDM_API void ndm_manager_shutdown(void);
NDM_API int64_t ndm_manager_add_http(const char* url, const char* page,
    const char* folder, const char* name, const char* headers_lines,
    const char* username, const char* password, const char* user_agent,
    int32_t thread_count, int64_t speed_limit_bps, int32_t retry_count,
    const char* per_host_settings);
NDM_API int64_t ndm_manager_add_hls(const char* url, const char* page,
    const char* folder, const char* name, const char* headers_lines,
    const char* username, const char* password, const char* user_agent,
    int32_t remux_to_mp4);
NDM_API int32_t ndm_manager_start(int64_t id);
NDM_API int32_t ndm_manager_pause(int64_t id);
NDM_API int32_t ndm_manager_resume(int64_t id);
NDM_API int32_t ndm_manager_queue_set_running(int32_t running);
NDM_API int32_t ndm_manager_queue_configure(int32_t max_concurrent, int32_t start_enabled,
    int32_t end_enabled, int32_t days_mask, int32_t start_hour, int32_t start_minute,
    int32_t end_hour, int32_t end_minute);
NDM_API int32_t ndm_manager_cancel(int64_t id);
NDM_API int32_t ndm_manager_remove(int64_t id, int32_t remove_output);
NDM_API int64_t ndm_manager_get_items_json(char* out_json, size_t capacity);
NDM_API void ndm_manager_set_event_callback(ndm_manager_event_callback callback, void* user_data);

#ifdef __cplusplus
}
#endif

#endif // NDM_ENGINE_H

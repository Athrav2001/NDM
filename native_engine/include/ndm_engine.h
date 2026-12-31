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

#ifdef __cplusplus
}
#endif

#endif // NDM_ENGINE_H

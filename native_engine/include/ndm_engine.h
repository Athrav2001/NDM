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

#ifdef __cplusplus
}
#endif

#endif // NDM_ENGINE_H

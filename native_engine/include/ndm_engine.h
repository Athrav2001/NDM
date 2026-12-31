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

// Returns static engine version string, e.g. "NDM-C++20-2.0.0".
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

// Matches filename/URL against comma/newline-separated rules.
// Returns 1 if matched (writes category name to out_name), 0 if no match.
NDM_API int32_t ndm_match_category_ext(
    const char* filename,
    const char* url,
    const char* ext_map_lines,
    char* out_name,
    size_t out_len
);

// AdBlock fast host/pattern matcher core.
// Load newline-separated domains/substrings.
NDM_API int32_t ndm_adblock_load_rules(const char* rules_text);
NDM_API int32_t ndm_adblock_rule_count(void);
// Returns 1 if URL should be blocked, 0 otherwise.
NDM_API int32_t ndm_adblock_should_block(const char* url);

#ifdef __cplusplus
}
#endif

#endif // NDM_ENGINE_H

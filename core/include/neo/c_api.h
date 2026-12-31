#pragma once

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#define NEO_API __declspec(dllexport)
#else
#define NEO_API __attribute__((visibility("default")))
#endif

// Frees strings returned by neo_* functions.
NEO_API void neo_free_string(char* ptr);

// Pure C++20 AdBlocker API (fast domain lookup for Dart FFI / Android WebView).
NEO_API void neo_adblock_clear(void);
NEO_API int32_t neo_adblock_load_rules_text(const char* rules_text);
NEO_API int32_t neo_adblock_should_block(const char* url_or_host);
NEO_API int64_t neo_adblock_blocked_count(void);
NEO_API int64_t neo_adblock_exception_count(void);

// Pure C++20 FIPS 180-4 SHA-256 checksum API.
NEO_API char* neo_sha256_string(const char* text);
NEO_API char* neo_sha256_file(const char* file_path);
NEO_API int32_t neo_sha256_verify_file(const char* file_path, const char* expected_hex);

// Pure C++20 HLS (.m3u8) parser API (returns JSON).
NEO_API char* neo_hls_parse_json(const char* playlist_text, const char* base_url);

// Pure C++20 GitHub Releases update checker API (returns JSON).
NEO_API char* neo_update_parse_release_json(const char* release_json,
                                            const char* current_version,
                                            const char* preferred_abi);
NEO_API int32_t neo_compare_versions(const char* a, const char* b);

// Pure C++20 Filename & URL utility API.
NEO_API char* neo_filename_from_url(const char* url, const char* fallback);
NEO_API char* neo_sanitize_filename(const char* name, const char* fallback);
NEO_API int32_t neo_is_hls_url(const char* url, const char* content_type);
NEO_API char* neo_extract_host(const char* url);

#ifdef __cplusplus
}
#endif

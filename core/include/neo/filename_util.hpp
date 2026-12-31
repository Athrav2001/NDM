#pragma once

#include <string>
#include <string_view>

namespace neo {

// Decode RFC 5987 / RFC 6266 Content-Disposition filename header values.
std::string decode_content_disposition_filename(std::string_view header_value);

// Sanitize a filename so it is safe on Android/Linux/Windows filesystems.
std::string sanitize_filename(std::string_view name, std::string_view fallback = "download");

// Extract a reasonable filename from a URL path.
std::string filename_from_url(std::string_view url, std::string_view fallback = "download");

// Return true if `candidate` is a valid non-empty filename without path traversal.
bool is_valid_filename(std::string_view candidate);

// Return true if `url` looks like an HTTP(S) URL.
bool is_http_url(std::string_view url);

// Return true if `url` or `content_type` indicates an HLS (.m3u8) playlist.
bool is_hls_url(std::string_view url, std::string_view content_type = "");

// Return the lowercase host from a URL (without port or path).
std::string extract_host(std::string_view url);

// Percent-decode a URL segment safely.
std::string url_decode(std::string_view input);

// Resolve a relative URL (e.g. HLS segment URI) against a base playlist URL.
std::string resolve_url(std::string_view base_url, std::string_view relative_url);

// Combine directory and filename safely.
std::string join_path(std::string_view dir, std::string_view name);

// Infer a common file extension from a MIME Content-Type (e.g. "video/mp4" -> ".mp4").
std::string extension_for_content_type(std::string_view content_type);

} // namespace neo

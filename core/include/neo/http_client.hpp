#pragma once

#include <atomic>
#include <cstdint>
#include <functional>
#include <map>
#include <optional>
#include <string>

namespace neo {

struct HttpRequest {
    std::string method = "GET";
    std::string url;
    std::map<std::string, std::string> headers;
    int connect_timeout_ms = 15000;
    int read_timeout_ms = 30000;
    bool follow_redirects = true;
};

struct HttpResponseMeta {
    int status_code = 0;
    std::string effective_url;
    std::map<std::string, std::string> headers; // lowercase keys
    int64_t content_length = -1;
    bool supports_ranges = false;
    std::string content_type;
    std::string content_disposition;
    std::string etag;
    std::string last_modified;
    std::string error;

    [[nodiscard]] bool is_ok() const { return status_code >= 200 && status_code < 300; }
    [[nodiscard]] std::string header(const std::string& lower_key) const;
};

// Called repeatedly with streamed body chunks. Return false to abort transfer.
using HttpDataCallback = std::function<bool(const uint8_t* data, size_t len)>;
using HttpHeaderCallback = std::function<bool(const HttpResponseMeta& meta)>;

// Platform-agnostic HTTP transport interface.
// On Android NDK, implemented via JNI -> HttpURLConnection / OkHttp for native TLS/proxy support.
// On Linux/CTest, implemented via MockHttpClient or native socket transport.
class HttpClient {
public:
    virtual ~HttpClient() = default;

    // Fetch headers/metadata only (HEAD or fallback GET with Range: bytes=0-0).
    virtual HttpResponseMeta head(const HttpRequest& req,
                                  const std::atomic<bool>* cancel_flag = nullptr) = 0;

    // Execute GET/Range request and stream bytes to `on_data`.
    virtual HttpResponseMeta stream(const HttpRequest& req,
                                    const HttpHeaderCallback& on_headers,
                                    const HttpDataCallback& on_data,
                                    const std::atomic<bool>* cancel_flag = nullptr) = 0;

    // Convenience helper to download small responses (e.g. M3U8 playlists or GitHub release JSON).
    bool get_string(const HttpRequest& req,
                    std::string& out_body,
                    HttpResponseMeta* out_meta = nullptr,
                    const std::atomic<bool>* cancel_flag = nullptr);
};

} // namespace neo

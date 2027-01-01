#pragma once

#include "ndm_engine.h"

#include <cstdint>
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <utility>

namespace ndm {

class IResponseInfo {
public:
    virtual ~IResponseInfo() = default;
    virtual bool is_successful() const noexcept = 0;
    virtual bool requires_auth() const noexcept = 0;
    virtual bool requires_basic_auth() const noexcept = 0;
    virtual bool resume_support() const noexcept = 0;
    virtual bool is_web_page() const noexcept = 0;
};

struct HttpResponseInfo final : IResponseInfo {
    int32_t status_code = 0;
    std::string message;
    std::string request_url;
    std::map<std::string, std::string> request_headers;
    std::map<std::string, std::string> response_headers;
    int64_t content_length = -1;
    int64_t total_length = -1;
    std::string file_name;
    bool partial = false;

    bool is_successful() const noexcept override { return status_code >= 200 && status_code <= 299; }
    bool requires_auth() const noexcept override { return status_code == 401; }
    bool requires_basic_auth() const noexcept override;
    bool resume_support() const noexcept override;
    bool is_web_page() const noexcept override;
    std::optional<std::string> header(const std::string& name) const;
    static HttpResponseInfo from_headers(int32_t status, std::string message, std::string url,
        std::map<std::string, std::string> request, std::map<std::string, std::string> response);
};

struct HttpSource {
    std::function<int64_t(uint8_t*, size_t)> read;
    std::function<void()> close;
};

template<class Response = HttpResponseInfo>
class Connection {
public:
    Connection(HttpSource source, int64_t content_length, Response info)
        : source_(std::move(source)), content_length_(content_length), response_info_(std::move(info)) {}
    ~Connection() { close(); }
    Connection(const Connection&) = delete;
    Connection& operator=(const Connection&) = delete;
    Connection(Connection&& other) noexcept
        : source_(std::move(other.source_)), content_length_(other.content_length_),
          response_info_(std::move(other.response_info_)), closed_(other.closed_) { other.closed_ = true; }
    int64_t read(uint8_t* out, size_t capacity) { return !closed_ && source_.read ? source_.read(out, capacity) : -1; }
    void close() { if (!closed_ && source_.close) source_.close(); closed_ = true; }
    int64_t content_length() const noexcept { return content_length_; }
    const Response& response_info() const noexcept { return response_info_; }
private:
    HttpSource source_;
    int64_t content_length_;
    Response response_info_;
    bool closed_ = false;
};

struct HttpCredentials {
    std::string link;
    std::map<std::string, std::string> headers;
    std::optional<std::string> username, password, user_agent;
    int64_t download_id = -1;
    int64_t speed_limit_bps = 0;
};

class UserAgent {
public:
    static constexpr const char* default_value =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36";
    static std::string get_default() { return default_value; }
};
class UserAgentProvider {
public:
    virtual ~UserAgentProvider() = default;
    virtual std::optional<std::string> get_user_agent() const = 0;
};

struct HttpRequest {
    std::string url;
    std::map<std::string, std::string> headers;
    bool get_body = false;
};
struct HttpExchange {
    HttpResponseInfo info;
    HttpSource source;
    int64_t content_length = -1;
};

class HttpDownloaderClient {
public:
    virtual ~HttpDownloaderClient() = default;
    HttpResponseInfo head(const HttpCredentials& credentials, std::optional<int64_t> start = {},
                          std::optional<int64_t> end = {}) const;
    Connection<> connect(const HttpCredentials& credentials, std::optional<int64_t> start = {},
                         std::optional<int64_t> end = {}) const;
    HttpResponseInfo test(const HttpCredentials& credentials) const;
    static std::map<std::string, std::string> default_headers_first();
    static std::map<std::string, std::string> default_headers_last();
    static std::pair<std::string, std::string> range_header(int64_t start, std::optional<int64_t> end);
protected:
    virtual HttpExchange perform(const HttpRequest& request) const = 0;
    virtual std::optional<std::string> custom_user_agent() const { return std::nullopt; }
private:
    HttpRequest make_request(const HttpCredentials&, std::optional<int64_t>, std::optional<int64_t>, bool) const;
};

// Platform adapters provide the actual HTTP exchange; request policy and response
// handling stay in this C++20 client and are shared by all transports.
class OkHttpHttpDownloaderClient final : public HttpDownloaderClient {
public:
    using Exchange = std::function<HttpExchange(const HttpRequest&)>;
    explicit OkHttpHttpDownloaderClient(Exchange exchange,
        std::shared_ptr<const UserAgentProvider> user_agent = {})
        : exchange_(std::move(exchange)), user_agent_(std::move(user_agent)) {}
protected:
    HttpExchange perform(const HttpRequest& request) const override;
    std::optional<std::string> custom_user_agent() const override;
private:
    Exchange exchange_;
    std::shared_ptr<const UserAgentProvider> user_agent_;
};

std::optional<std::string> extract_file_name_from_content_disposition(const std::string& value);

} // namespace ndm

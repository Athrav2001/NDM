#include "ndm_http.hpp"

#include <algorithm>
#include <cctype>
#include <stdexcept>

namespace ndm {
namespace {
std::string lower(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
std::string base64(const std::string& input) {
    static constexpr char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    uint32_t bits = 0;
    int count = 0;
    for (const unsigned char byte : input) {
        bits = (bits << 8U) | byte;
        count += 8;
        while (count >= 6) { count -= 6; out.push_back(alphabet[(bits >> static_cast<unsigned int>(count)) & 0x3fU]); }
    }
    if (count > 0) out.push_back(alphabet[(bits << static_cast<unsigned int>(6 - count)) & 0x3fU]);
    while (out.size() % 4 != 0) out.push_back('=');
    return out;
}
std::map<std::string, std::string> normalized(std::map<std::string, std::string> values) {
    std::map<std::string, std::string> result;
    for (auto& [key, value] : values) result[lower(std::move(key))] = std::move(value);
    return result;
}
}

bool HttpResponseInfo::requires_basic_auth() const noexcept {
    const auto it = response_headers.find("www-authenticate");
    return requires_auth() && it != response_headers.end() && lower(it->second).find("basic") != std::string::npos;
}
bool HttpResponseInfo::resume_support() const noexcept { return partial && content_length >= 0 && total_length >= 0; }
bool HttpResponseInfo::is_web_page() const noexcept {
    const auto it = response_headers.find("content-type");
    return it != response_headers.end() && lower(it->second).find("text/html") != std::string::npos;
}
std::optional<std::string> HttpResponseInfo::header(const std::string& name) const {
    const auto it = response_headers.find(lower(name));
    return it == response_headers.end() ? std::nullopt : std::optional<std::string>(it->second);
}
HttpResponseInfo HttpResponseInfo::from_headers(int32_t status, std::string msg, std::string url,
    std::map<std::string, std::string> request, std::map<std::string, std::string> response) {
    HttpResponseInfo result;
    result.status_code = status;
    result.message = std::move(msg);
    result.request_url = std::move(url);
    result.request_headers = normalized(std::move(request));
    result.response_headers = normalized(std::move(response));
    std::string lines;
    for (const auto& [key, value] : result.response_headers) lines += key + ": " + value + "\n";
    char filename[4096]{};
    int32_t success = 0, resume = 0, auth = 0, basic = 0, web = 0;
    if (ndm_http_response_info(status, result.request_url.c_str(), lines.c_str(), &success,
        &result.content_length, &result.total_length, &resume, &auth, &basic, &web,
        filename, sizeof(filename)) != 0) throw std::runtime_error("could not parse HTTP response metadata");
    (void)success; (void)resume; (void)auth; (void)basic; (void)web;
    result.partial = status == 206;
    result.file_name = filename;
    return result;
}

std::map<std::string, std::string> HttpDownloaderClient::default_headers_first() { return {}; }
std::map<std::string, std::string> HttpDownloaderClient::default_headers_last() { return {{"accept-encoding", "identity"}}; }
std::pair<std::string, std::string> HttpDownloaderClient::range_header(int64_t start, std::optional<int64_t> end) {
    return {"Range", "bytes=" + std::to_string(start) + "-" + (end ? std::to_string(*end) : std::string{})};
}
HttpRequest HttpDownloaderClient::make_request(const HttpCredentials& credentials, std::optional<int64_t> start,
    std::optional<int64_t> end, bool get_body) const {
    HttpRequest request;
    request.url = credentials.link;
    request.get_body = get_body;
    auto add = [&request](const auto& values) { for (const auto& [key, value] : values) request.headers[key] = value; };
    add(default_headers_first());
    if (!credentials.user_agent) request.headers["User-Agent"] = custom_user_agent().value_or(UserAgent::get_default());
    for (const auto& [key, value] : credentials.headers) {
        const auto normalized_key = lower(key);
        if (normalized_key != "host" && normalized_key != "range") request.headers[key] = value;
    }
    add(default_headers_last());
    if (credentials.username && !credentials.username->empty() && credentials.password && !credentials.password->empty())
        request.headers["Authorization"] = "Basic " + base64(*credentials.username + ":" + *credentials.password);
    if (credentials.user_agent) request.headers["User-Agent"] = *credentials.user_agent;
    if (credentials.download_id >= 0) request.headers["X-NDM-Download-Id"] = std::to_string(credentials.download_id);
    if (credentials.speed_limit_bps > 0) request.headers["X-NDM-Speed-Limit"] = std::to_string(credentials.speed_limit_bps);
    if (start) { const auto [key, value] = range_header(*start, end); request.headers[key] = value; }
    return request;
}
HttpResponseInfo HttpDownloaderClient::head(const HttpCredentials& credentials, std::optional<int64_t> start,
    std::optional<int64_t> end) const {
    return perform(make_request(credentials, start, end, false)).info;
}
Connection<> HttpDownloaderClient::connect(const HttpCredentials& credentials, std::optional<int64_t> start,
    std::optional<int64_t> end) const {
    auto exchange = perform(make_request(credentials, start, end, true));
    return Connection<>(std::move(exchange.source), exchange.content_length, std::move(exchange.info));
}
HttpResponseInfo HttpDownloaderClient::test(const HttpCredentials& credentials) const {
    try {
        auto response = head(credentials, 0, 255);
        if (response.is_successful() && response.total_length != 256) return response;
    } catch (...) {}
    return head(credentials);
}
HttpExchange OkHttpHttpDownloaderClient::perform(const HttpRequest& request) const {
    if (!exchange_) throw std::logic_error("HTTP exchange callback is not configured");
    return exchange_(request);
}
std::optional<std::string> OkHttpHttpDownloaderClient::custom_user_agent() const {
    return user_agent_ ? user_agent_->get_user_agent() : std::nullopt;
}
std::optional<std::string> extract_file_name_from_content_disposition(const std::string& value) {
    char out[4096]{};
    const auto result = ndm_extract_filename_from_disposition(value.c_str(), out, sizeof(out));
    return result == 1 ? std::optional<std::string>(out) : std::nullopt;
}
} // namespace ndm

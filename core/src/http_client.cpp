#include "neo/http_client.hpp"

namespace neo {

std::string HttpResponseMeta::header(const std::string& lower_key) const {
    auto it = headers.find(lower_key);
    return it == headers.end() ? std::string{} : it->second;
}

bool HttpClient::get_string(const HttpRequest& req,
                            std::string& out_body,
                            HttpResponseMeta* out_meta,
                            const std::atomic<bool>* cancel_flag) {
    out_body.clear();
    HttpResponseMeta meta = stream(
        req,
        nullptr,
        [&out_body](const uint8_t* data, size_t len) {
            out_body.append(reinterpret_cast<const char*>(data), len);
            return out_body.size() <= 16 * 1024 * 1024; // 16 MiB safety cap
        },
        cancel_flag);
    if (out_meta) *out_meta = meta;
    return meta.is_ok();
}

} // namespace neo

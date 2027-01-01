#include "ndm_extractors.hpp"

#include <algorithm>
#include <array>
#include <sstream>

namespace ndm {
namespace {
std::string native_output(int32_t (*function)(const char*, char*, size_t), const char* input, int32_t* count) {
    std::vector<char> buffer(1U << 20U);
    const auto result = function(input, buffer.data(), buffer.size());
    if (result < 0) throw std::runtime_error("native extractor failed with code " + std::to_string(result));
    if (count) *count = result;
    return buffer.data();
}
std::string curl_output(const std::string& line) {
    std::vector<char> buffer(1U << 20U);
    const auto result = ndm_parse_curl(line.c_str(), buffer.data(), buffer.size());
    if (result < 0) throw std::runtime_error("curl command parsing failed");
    return result == 0 ? std::string{} : std::string(buffer.data());
}
}
std::vector<std::string> StringUrlExtractor::extract(const std::string& input) const {
    int32_t count = 0;
    const auto output = native_output(ndm_extract_urls, input.c_str(), &count);
    std::vector<std::string> result;
    std::istringstream lines(output);
    std::string line;
    while (std::getline(lines, line)) if (!line.empty()) result.push_back(std::move(line));
    if (static_cast<int32_t>(result.size()) != count) throw std::runtime_error("URL extractor returned an inconsistent result count");
    return result;
}
std::vector<HttpDownloadCredentials> DownloadCredentialsFromCurl::extract(const std::string& input) const {
    std::vector<HttpDownloadCredentials> result;
    std::istringstream lines(input);
    std::string line;
    while (std::getline(lines, line)) {
        const auto first = line.find_first_not_of(" \t\r");
        if (first == std::string::npos || line.compare(first, 4, "curl") != 0) continue;
        const auto output = curl_output(line);
        if (output.empty()) continue;
        HttpDownloadCredentials credentials;
        std::istringstream fields(output);
        std::string field;
        while (std::getline(fields, field)) {
            const auto first_tab = field.find('\t');
            if (first_tab == std::string::npos) continue;
            const auto kind = field.substr(0, first_tab);
            const auto rest = field.substr(first_tab + 1);
            if (kind == "URL") credentials.url = rest;
            else if (kind == "USER") credentials.user = rest;
            else if (kind == "PASS") credentials.pass = rest;
            else if (kind == "HEADER") {
                const auto second_tab = rest.find('\t');
                if (second_tab != std::string::npos) credentials.request_headers[rest.substr(0, second_tab)] = rest.substr(second_tab + 1);
            }
        }
        if (!credentials.url.empty()) result.push_back(std::move(credentials));
    }
    return result;
}
std::vector<std::string> DownloadCredentialsFromCurl::generate(const std::vector<HttpDownloadCredentials>& credentials) {
    std::vector<std::string> result;
    result.reserve(credentials.size());
    for (const auto& item : credentials) {
        std::ostringstream headers;
        bool first = true;
        for (const auto& [key, value] : item.request_headers) {
            if (!first) headers << '\n';
            first = false;
            headers << key << ": " << value;
        }
        std::vector<char> command(1U << 20U);
        const auto status = ndm_generate_curl(item.url.c_str(), headers.str().c_str(),
            item.user ? item.user->c_str() : nullptr, item.pass ? item.pass->c_str() : nullptr,
            command.data(), command.size());
        if (status != 0) throw std::runtime_error("could not generate curl command");
        result.emplace_back(command.data());
    }
    return result;
}
std::vector<HttpDownloadCredentials> DownloadCredentialFromStringExtractor::extract(const std::string& input) const {
    std::vector<HttpDownloadCredentials> result;
    if (!create_) return result;
    for (const auto& url : StringUrlExtractor{}.extract(input)) {
        auto credentials = create_(url);
        if (credentials) result.push_back(std::move(*credentials));
    }
    return result;
}
} // namespace ndm

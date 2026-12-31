#pragma once

#include "ndm_http_download.hpp"

#include <functional>
#include <optional>
#include <string>
#include <vector>

namespace ndm {

template<class Input, class Output>
class Extractor {
public:
    virtual ~Extractor() = default;
    virtual Output extract(const Input& input) const = 0;
};
template<class Input>
class DownloadCredentialExtractor : public Extractor<Input, std::vector<HttpDownloadCredentials>> {};

class StringUrlExtractor final : public Extractor<std::string, std::vector<std::string>> {
public:
    std::vector<std::string> extract(const std::string& input) const override;
};
class DownloadCredentialsFromCurl final : public DownloadCredentialExtractor<std::string> {
public:
    std::vector<HttpDownloadCredentials> extract(const std::string& input) const override;
    static std::vector<std::string> generate(const std::vector<HttpDownloadCredentials>& credentials);
};
class DownloadCredentialFromStringExtractor final : public DownloadCredentialExtractor<std::string> {
public:
    using CreateMinimumCredentials = std::function<std::optional<HttpDownloadCredentials>(const std::string&)>;
    explicit DownloadCredentialFromStringExtractor(CreateMinimumCredentials create) : create_(std::move(create)) {}
    std::vector<HttpDownloadCredentials> extract(const std::string& input) const override;
private:
    CreateMinimumCredentials create_;
};

} // namespace ndm

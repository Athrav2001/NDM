#pragma once

#include <string>
#include <vector>

namespace neo {

struct ReleaseAsset {
    std::string name;
    std::string download_url;
    int64_t size_bytes = 0;
};

struct UpdateInfo {
    bool available = false;
    std::string current_version;
    std::string latest_version;
    std::string release_name;
    std::string body;
    std::string apk_url;
    std::string apk_name;
    std::string sha256_url;
    std::vector<ReleaseAsset> assets;
};

// Compares semantic version strings like "1.2.3" vs "v1.10.0".
// Returns <0 if a < b, 0 if equal, >0 if a > b.
int compare_versions(const std::string& a, const std::string& b);

// Parses GitHub Releases latest JSON response and matches an APK + optional .sha256 checksum asset.
UpdateInfo parse_github_release_json(const std::string& json_text,
                                     const std::string& current_version,
                                     const std::string& preferred_abi = "arm64-v8a");

// Extracts the first 64-hex-character SHA-256 digest from a `.sha256` file content.
std::string extract_sha256_from_text(const std::string& text);

} // namespace neo

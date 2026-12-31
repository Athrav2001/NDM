#include "neo/update_checker.hpp"

#include "neo/json.hpp"
#include <algorithm>
#include <cctype>
#include <sstream>

namespace neo {

namespace {

std::vector<int> parse_version_numbers(const std::string& ver) {
    std::string s = ver;
    if (!s.empty() && (s[0] == 'v' || s[0] == 'V')) s.erase(0, 1);
    size_t dash = s.find_first_of("-+");
    if (dash != std::string::npos) s.resize(dash);

    std::vector<int> nums;
    std::stringstream ss(s);
    std::string part;
    while (std::getline(ss, part, '.')) {
        int val = 0;
        for (char c : part) {
            if (std::isdigit(static_cast<unsigned char>(c))) {
                val = val * 10 + (c - '0');
            } else {
                break;
            }
        }
        nums.push_back(val);
    }
    return nums;
}

std::string to_lower_ascii(std::string s) {
    for (char& c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return s;
}

bool ends_with(const std::string& s, const std::string& suffix) {
    return s.size() >= suffix.size() &&
           s.compare(s.size() - suffix.size(), suffix.size(), suffix) == 0;
}

} // namespace

int compare_versions(const std::string& a, const std::string& b) {
    auto na = parse_version_numbers(a);
    auto nb = parse_version_numbers(b);
    size_t n = std::max(na.size(), nb.size());
    for (size_t i = 0; i < n; ++i) {
        int va = i < na.size() ? na[i] : 0;
        int vb = i < nb.size() ? nb[i] : 0;
        if (va < vb) return -1;
        if (va > vb) return 1;
    }
    return 0;
}

UpdateInfo parse_github_release_json(const std::string& json_text,
                                     const std::string& current_version,
                                     const std::string& preferred_abi) {
    UpdateInfo info;
    info.current_version = current_version;

    auto root = JsonValue::parse(json_text);
    if (!root || !root->is_object()) return info;

    info.latest_version = root->get_string("tag_name");
    info.release_name = root->get_string("name", info.latest_version);
    info.body = root->get_string("body");

    if (!info.latest_version.empty() && compare_versions(current_version, info.latest_version) < 0) {
        info.available = true;
    }

    const auto* assets_val = root->get("assets");
    if (!assets_val || !assets_val->is_array()) return info;

    std::string abi_lower = to_lower_ascii(preferred_abi);
    std::string fallback_apk_url;
    std::string fallback_apk_name;

    for (const auto& a : assets_val->as_array()) {
        if (!a.is_object()) continue;
        ReleaseAsset asset;
        asset.name = a.get_string("name");
        asset.download_url = a.get_string("browser_download_url");
        asset.size_bytes = a.get_int("size", 0);
        if (asset.name.empty() || asset.download_url.empty()) continue;

        std::string lower_name = to_lower_ascii(asset.name);
        if (ends_with(lower_name, ".apk")) {
            if (!abi_lower.empty() && lower_name.find(abi_lower) != std::string::npos) {
                info.apk_url = asset.download_url;
                info.apk_name = asset.name;
            } else if (lower_name.find("universal") != std::string::npos && fallback_apk_url.empty()) {
                fallback_apk_url = asset.download_url;
                fallback_apk_name = asset.name;
            } else if (fallback_apk_url.empty()) {
                fallback_apk_url = asset.download_url;
                fallback_apk_name = asset.name;
            }
        }
        info.assets.push_back(std::move(asset));
    }

    if (info.apk_url.empty()) {
        info.apk_url = fallback_apk_url;
        info.apk_name = fallback_apk_name;
    }

    // Match corresponding .sha256 asset if present.
    if (!info.apk_name.empty()) {
        std::string target_sha = to_lower_ascii(info.apk_name + ".sha256");
        for (const auto& asset : info.assets) {
            std::string lower_name = to_lower_ascii(asset.name);
            if (lower_name == target_sha) {
                info.sha256_url = asset.download_url;
                break;
            }
        }
    }

    return info;
}

std::string extract_sha256_from_text(const std::string& text) {
    size_t run = 0;
    size_t start = 0;
    for (size_t i = 0; i < text.size(); ++i) {
        unsigned char c = static_cast<unsigned char>(text[i]);
        if (std::isxdigit(c)) {
            if (run == 0) start = i;
            ++run;
            if (run == 64) {
                return to_lower_ascii(text.substr(start, 64));
            }
        } else {
            run = 0;
        }
    }
    return {};
}

} // namespace neo

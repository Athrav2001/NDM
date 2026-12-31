#pragma once

#include <mutex>
#include <string>
#include <string_view>
#include <unordered_set>
#include <vector>

namespace neo {

// High-speed AdBlocker supporting hosts lists ("0.0.0.0 ads.example.com")
// and ABP / uBO rules ("||domain^", "@@||allow.example.com^").
class AdBlockEngine {
public:
    AdBlockEngine() = default;

    // Clears all loaded rules.
    void clear();

    // Loads rules from a multiline text buffer (hosts format or ABP/uBO).
    // Returns number of rules added.
    size_t load_rules_text(std::string_view text);

    // Loads rules from a file path on disk.
    bool load_rules_file(const std::string& path, size_t* out_added = nullptr);

    // Checks if a full URL or bare hostname should be blocked.
    [[nodiscard]] bool should_block(std::string_view url_or_host) const;

    [[nodiscard]] size_t blocked_count() const;
    [[nodiscard]] size_t exception_count() const;

private:
    static std::string normalize_domain(std::string_view raw);
    [[nodiscard]] bool matches_domain_set(const std::unordered_set<std::string>& set,
                                          std::string_view host) const;

    mutable std::mutex mutex_;
    std::unordered_set<std::string> blocked_domains_;
    std::unordered_set<std::string> exception_domains_;
};

} // namespace neo

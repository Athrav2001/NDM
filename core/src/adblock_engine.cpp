#include "neo/adblock_engine.hpp"

#include "neo/filename_util.hpp"
#include <cctype>
#include <fstream>
#include <sstream>

namespace neo {

namespace {

std::string trim_sv(std::string_view sv) {
    size_t start = 0;
    while (start < sv.size() && std::isspace(static_cast<unsigned char>(sv[start]))) ++start;
    size_t end = sv.size();
    while (end > start && std::isspace(static_cast<unsigned char>(sv[end - 1]))) --end;
    return std::string(sv.substr(start, end - start));
}

std::string to_lower_ascii(std::string s) {
    for (char& c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return s;
}

} // namespace

void AdBlockEngine::clear() {
    std::lock_guard<std::mutex> lock(mutex_);
    blocked_domains_.clear();
    exception_domains_.clear();
}

std::string AdBlockEngine::normalize_domain(std::string_view raw) {
    std::string d = to_lower_ascii(trim_sv(raw));
    if (d.empty()) return {};
    // Strip trailing dot or caret or slash.
    while (!d.empty() && (d.back() == '.' || d.back() == '^' || d.back() == '/')) d.pop_back();
    if (d.empty()) return {};
    if (d == "localhost" || d == "localhost.localdomain" || d == "0.0.0.0" || d == "127.0.0.1") {
        return {};
    }
    // Reject rules with spaces or wildcards for fast domain hash lookup.
    if (d.find_first_of(" \t*?[]()") != std::string::npos) return {};
    if (d.find('.') == std::string::npos) return {};
    return d;
}

size_t AdBlockEngine::load_rules_text(std::string_view text) {
    size_t added = 0;
    std::lock_guard<std::mutex> lock(mutex_);

    size_t pos = 0;
    while (pos < text.size()) {
        size_t nl = text.find('\n', pos);
        std::string_view raw_line = (nl == std::string_view::npos)
                                        ? text.substr(pos)
                                        : text.substr(pos, nl - pos);
        pos = (nl == std::string_view::npos) ? text.size() : nl + 1;

        std::string line = trim_sv(raw_line);
        if (line.empty() || line[0] == '#' || line[0] == '!' || line[0] == '[') continue;

        // Strip inline comments in hosts files.
        size_t hash = line.find('#');
        if (hash != std::string::npos) line = trim_sv(line.substr(0, hash));
        if (line.empty()) continue;

        // ABP/uBO exception rule: @@||domain^
        if (line.rfind("@@||", 0) == 0) {
            std::string body = line.substr(4);
            size_t end = body.find_first_of("^/$");
            if (end != std::string::npos) body.resize(end);
            std::string dom = normalize_domain(body);
            if (!dom.empty() && exception_domains_.insert(std::move(dom)).second) {
                ++added;
            }
            continue;
        }

        // ABP/uBO block rule: ||domain^
        if (line.rfind("||", 0) == 0) {
            std::string body = line.substr(2);
            size_t end = body.find_first_of("^/$");
            if (end != std::string::npos) body.resize(end);
            std::string dom = normalize_domain(body);
            if (!dom.empty() && blocked_domains_.insert(std::move(dom)).second) {
                ++added;
            }
            continue;
        }

        // Hosts file format: "0.0.0.0 ads.example.com" or "127.0.0.1 ads.example.com"
        if (line.rfind("0.0.0.0", 0) == 0 || line.rfind("127.0.0.1", 0) == 0 ||
            line.rfind("::1", 0) == 0 || line.rfind("::", 0) == 0) {
            std::istringstream iss(line);
            std::string ip;
            iss >> ip;
            std::string host;
            while (iss >> host) {
                std::string dom = normalize_domain(host);
                if (!dom.empty() && blocked_domains_.insert(std::move(dom)).second) {
                    ++added;
                }
            }
            continue;
        }

        // Plain domain line
        std::string dom = normalize_domain(line);
        if (!dom.empty() && blocked_domains_.insert(std::move(dom)).second) {
            ++added;
        }
    }
    return added;
}

bool AdBlockEngine::load_rules_file(const std::string& path, size_t* out_added) {
    std::ifstream in(path, std::ios::binary);
    if (!in.is_open()) return false;
    std::ostringstream oss;
    oss << in.rdbuf();
    size_t count = load_rules_text(oss.str());
    if (out_added) *out_added = count;
    return true;
}

bool AdBlockEngine::matches_domain_set(const std::unordered_set<std::string>& set,
                                       std::string_view host) const {
    if (set.empty() || host.empty()) return false;
    std::string current(host);
    while (true) {
        if (set.find(current) != set.end()) return true;
        size_t dot = current.find('.');
        if (dot == std::string::npos) break;
        current = current.substr(dot + 1);
    }
    return false;
}

bool AdBlockEngine::should_block(std::string_view url_or_host) const {
    std::string host = (url_or_host.find("://") != std::string_view::npos ||
                        url_or_host.find('/') != std::string_view::npos)
                           ? extract_host(url_or_host)
                           : to_lower_ascii(trim_sv(url_or_host));
    if (host.empty()) return false;

    std::lock_guard<std::mutex> lock(mutex_);
    if (matches_domain_set(exception_domains_, host)) return false;
    return matches_domain_set(blocked_domains_, host);
}

size_t AdBlockEngine::blocked_count() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return blocked_domains_.size();
}

size_t AdBlockEngine::exception_count() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return exception_domains_.size();
}

} // namespace neo

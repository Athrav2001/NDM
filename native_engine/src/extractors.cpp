#include "ndm_core.hpp"

#include <algorithm>
#include <cctype>
#include <iomanip>
#include <regex>
#include <sstream>
#include <unordered_set>

namespace ndm::core {

namespace {

std::string shell_single_quote(const std::string& value) {
    std::string out;
    out.reserve(value.size() + 2);
    out.push_back('\'');
    for (char c : value) {
        if (c == '\'') out.append("'\"'\"'");
        else out.push_back(c);
    }
    out.push_back('\'');
    return out;
}

std::string format_index(int32_t value, int32_t width) {
    std::ostringstream oss;
    if (value < 0) {
        oss << '-';
        if (width > 0) oss << std::setw(width) << std::setfill('0') << (-static_cast<int64_t>(value));
        else oss << (-static_cast<int64_t>(value));
    } else {
        if (width > 0) oss << std::setw(width) << std::setfill('0') << value;
        else oss << value;
    }
    return oss.str();
}

} // namespace

bool is_valid_url(const std::string& url) {
    const std::string s = trim(url);
    if (s.empty()) return false;
    const std::string ls = to_lower(s);
    size_t scheme_end = 0;
    if (ls.rfind("https://", 0) == 0) scheme_end = 8;
    else if (ls.rfind("http://", 0) == 0) scheme_end = 7;
    else if (ls.rfind("ftp://", 0) == 0) scheme_end = 6;
    else if (ls.rfind("file://", 0) == 0) return s.size() > 7;
    else return false;

    if (s.size() <= scheme_end) return false;
    for (unsigned char c : s) {
        if (std::isspace(c)) return false;
    }
    const size_t slash = s.find('/', scheme_end);
    const size_t q = s.find('?', scheme_end);
    const size_t end = std::min(slash, q);
    const std::string host = end == std::string::npos ? s.substr(scheme_end) : s.substr(scheme_end, end - scheme_end);
    return !host.empty();
}

std::vector<std::string> extract_urls(const std::string& text) {
    std::vector<std::string> urls;
    std::unordered_set<std::string> seen;
    auto add = [&](const std::string& u) {
        if (is_valid_url(u) && seen.insert(u).second) urls.push_back(u);
    };

    // Pass 1: line-by-line (OG StringUrlExtractor.byEachLine)
    {
        std::istringstream iss(text);
        std::string line;
        while (std::getline(iss, line)) {
            const std::string t = trim(line);
            if (!t.empty()) add(t);
        }
    }

    // Pass 2: regex fallback (OG StringUrlExtractor.byRegex)
    if (urls.empty()) {
        try {
            const std::regex re(R"re(\b(?:https?|ftp|file)://[-a-zA-Z0-9+&@#/%?=~_|!:,.;]*[-a-zA-Z0-9+&@#/%=~_|])re");
            auto begin = std::sregex_iterator(text.begin(), text.end(), re);
            auto end = std::sregex_iterator();
            for (auto it = begin; it != end; ++it) add(it->str());
        } catch (...) {}
    }
    return urls;
}

bool parse_curl(const std::string& curl_cmd, CurlCredentials& out) {
    out = CurlCredentials{};
    if (curl_cmd.empty()) return false;
    try {
        const std::regex url_re(R"re(curl\s+(?:-[A-Za-z]+\s+)*(?:"([^"]+)"|'([^']+)'|(\S+)))re");
        std::smatch m;
        if (std::regex_search(curl_cmd, m, url_re)) {
            if (m[1].matched) out.url = m[1].str();
            else if (m[2].matched) out.url = m[2].str();
            else if (m[3].matched) out.url = m[3].str();
        }
        const std::regex h_re(R"re(-H\s+(?:"([^"]+)"|'([^']+)'))re");
        auto h_begin = std::sregex_iterator(curl_cmd.begin(), curl_cmd.end(), h_re);
        auto h_end = std::sregex_iterator();
        for (auto it = h_begin; it != h_end; ++it) {
            const std::string h = (*it)[1].matched ? (*it)[1].str() : (*it)[2].str();
            const size_t colon = h.find(':');
            if (colon != std::string::npos) {
                const std::string k = trim(h.substr(0, colon));
                const std::string v = trim(h.substr(colon + 1));
                if (!k.empty() && !v.empty()) out.headers[k] = v;
            }
        }
        const std::regex u_re(R"re((?:-u|--user)\s+(?:"([^"]+)"|'([^']+)'|(\S+)))re");
        if (std::regex_search(curl_cmd, m, u_re)) {
            const std::string spec = m[1].matched ? m[1].str() : (m[2].matched ? m[2].str() : m[3].str());
            const size_t colon = spec.find(':');
            if (colon != std::string::npos) {
                out.user = trim(spec.substr(0, colon));
                out.pass = trim(spec.substr(colon + 1));
            } else {
                out.user = trim(spec);
            }
        }
    } catch (...) {
        return false;
    }
    return !out.url.empty();
}

std::string generate_curl(const std::string& url, const HeaderMap& headers,
                          const std::string& user, const std::string& pass) {
    std::string out = "curl " + shell_single_quote(url);
    for (const auto& [k, v] : headers) {
        const std::string tk = trim(k);
        const std::string tv = trim(v);
        if (!tk.empty() && !tv.empty()) {
            out += " -H " + shell_single_quote(tk + ": " + tv);
        }
    }
    if (!user.empty()) {
        std::string spec = user;
        if (!pass.empty()) spec += ":" + pass;
        out += " -u " + shell_single_quote(spec);
    }
    return out;
}

std::vector<std::string> expand_batch_wildcard(const std::string& template_url,
                                               int32_t from_val, int32_t to_val,
                                               int32_t len_mode, int32_t custom_len) {
    std::vector<std::string> out;
    if (template_url.empty()) return out;
    const int64_t count = std::llabs(static_cast<int64_t>(to_val) - static_cast<int64_t>(from_val)) + 1;
    if (count < 1 || count > 1000) return out;

    const int32_t step = to_val >= from_val ? 1 : -1;
    int32_t width = 0;
    if (len_mode == 0) {
        const int64_t max_abs = std::max(std::llabs(static_cast<int64_t>(from_val)),
                                         std::llabs(static_cast<int64_t>(to_val)));
        width = static_cast<int32_t>(std::to_string(max_abs).size());
    } else if (len_mode == 2) {
        width = std::clamp<int32_t>(custom_len, 1, 10);
    }

    out.reserve(static_cast<size_t>(count));
    for (int64_t i = 0; i < count; ++i) {
        const int32_t val = from_val + static_cast<int32_t>(i * step);
        const std::string num_str = format_index(val, width);
        std::string expanded;
        expanded.reserve(template_url.size() + num_str.size());
        for (char c : template_url) {
            if (c == '*') expanded += num_str;
            else expanded.push_back(c);
        }
        out.push_back(std::move(expanded));
    }
    return out;
}

} // namespace ndm::core

#include "neo/json.hpp"

#include <cctype>
#include <cstdlib>
#include <iomanip>
#include <sstream>

namespace neo {

namespace {

const std::string kEmptyString;
const JsonValue::Array kEmptyArray;
const JsonValue::Object kEmptyObject;

void append_escaped(std::string& out, const std::string& s) {
    out.push_back('"');
    for (unsigned char c : s) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    std::ostringstream oss;
                    oss << "\\u" << std::hex << std::setw(4) << std::setfill('0') << static_cast<int>(c);
                    out += oss.str();
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    out.push_back('"');
}

class Parser {
public:
    explicit Parser(const std::string& text) : text_(text) {}

    std::optional<JsonValue> parse_root(std::string* err) {
        skip_ws();
        auto val = parse_value(err);
        if (!val) return std::nullopt;
        skip_ws();
        if (pos_ != text_.size()) {
            if (err) *err = "Trailing characters after JSON value";
            return std::nullopt;
        }
        return val;
    }

private:
    void skip_ws() {
        while (pos_ < text_.size() && std::isspace(static_cast<unsigned char>(text_[pos_]))) ++pos_;
    }

    bool consume(char expected) {
        if (pos_ < text_.size() && text_[pos_] == expected) {
            ++pos_;
            return true;
        }
        return false;
    }

    std::optional<JsonValue> parse_value(std::string* err) {
        skip_ws();
        if (pos_ >= text_.size()) {
            if (err) *err = "Unexpected end of JSON";
            return std::nullopt;
        }
        char c = text_[pos_];
        if (c == '{') return parse_object(err);
        if (c == '[') return parse_array(err);
        if (c == '"') {
            auto s = parse_string(err);
            if (!s) return std::nullopt;
            return JsonValue(std::move(*s));
        }
        if (c == 't' && text_.compare(pos_, 4, "true") == 0) {
            pos_ += 4;
            return JsonValue(true);
        }
        if (c == 'f' && text_.compare(pos_, 5, "false") == 0) {
            pos_ += 5;
            return JsonValue(false);
        }
        if (c == 'n' && text_.compare(pos_, 4, "null") == 0) {
            pos_ += 4;
            return JsonValue(nullptr);
        }
        if (c == '-' || std::isdigit(static_cast<unsigned char>(c))) {
            return parse_number(err);
        }
        if (err) *err = std::string("Unexpected character: ") + c;
        return std::nullopt;
    }

    std::optional<JsonValue> parse_object(std::string* err) {
        ++pos_; // '{'
        JsonValue::Object obj;
        skip_ws();
        if (consume('}')) return JsonValue(std::move(obj));

        while (true) {
            skip_ws();
            if (pos_ >= text_.size() || text_[pos_] != '"') {
                if (err) *err = "Expected string key in object";
                return std::nullopt;
            }
            auto key = parse_string(err);
            if (!key) return std::nullopt;
            skip_ws();
            if (!consume(':')) {
                if (err) *err = "Expected ':' after key";
                return std::nullopt;
            }
            auto val = parse_value(err);
            if (!val) return std::nullopt;
            obj[std::move(*key)] = std::move(*val);
            skip_ws();
            if (consume('}')) break;
            if (!consume(',')) {
                if (err) *err = "Expected ',' or '}' in object";
                return std::nullopt;
            }
        }
        return JsonValue(std::move(obj));
    }

    std::optional<JsonValue> parse_array(std::string* err) {
        ++pos_; // '['
        JsonValue::Array arr;
        skip_ws();
        if (consume(']')) return JsonValue(std::move(arr));

        while (true) {
            auto val = parse_value(err);
            if (!val) return std::nullopt;
            arr.push_back(std::move(*val));
            skip_ws();
            if (consume(']')) break;
            if (!consume(',')) {
                if (err) *err = "Expected ',' or ']' in array";
                return std::nullopt;
            }
        }
        return JsonValue(std::move(arr));
    }

    std::optional<std::string> parse_string(std::string* err) {
        ++pos_; // '"'
        std::string out;
        while (pos_ < text_.size()) {
            char c = text_[pos_++];
            if (c == '"') return out;
            if (c == '\\') {
                if (pos_ >= text_.size()) break;
                char esc = text_[pos_++];
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        if (pos_ + 4 > text_.size()) {
                            if (err) *err = "Invalid \\u escape";
                            return std::nullopt;
                        }
                        std::string hex = text_.substr(pos_, 4);
                        pos_ += 4;
                        unsigned long code = std::strtoul(hex.c_str(), nullptr, 16);
                        if (code <= 0x7f) {
                            out.push_back(static_cast<char>(code));
                        } else if (code <= 0x7ff) {
                            out.push_back(static_cast<char>(0xc0 | (code >> 6)));
                            out.push_back(static_cast<char>(0x80 | (code & 0x3f)));
                        } else {
                            out.push_back(static_cast<char>(0xe0 | (code >> 12)));
                            out.push_back(static_cast<char>(0x80 | ((code >> 6) & 0x3f)));
                            out.push_back(static_cast<char>(0x80 | (code & 0x3f)));
                        }
                        break;
                    }
                    default:
                        out.push_back(esc);
                        break;
                }
            } else {
                out.push_back(c);
            }
        }
        if (err) *err = "Unterminated string literal";
        return std::nullopt;
    }

    std::optional<JsonValue> parse_number(std::string* err) {
        size_t start = pos_;
        bool is_float = false;
        if (text_[pos_] == '-') ++pos_;
        while (pos_ < text_.size() && std::isdigit(static_cast<unsigned char>(text_[pos_]))) ++pos_;
        if (pos_ < text_.size() && text_[pos_] == '.') {
            is_float = true;
            ++pos_;
            while (pos_ < text_.size() && std::isdigit(static_cast<unsigned char>(text_[pos_]))) ++pos_;
        }
        if (pos_ < text_.size() && (text_[pos_] == 'e' || text_[pos_] == 'E')) {
            is_float = true;
            ++pos_;
            if (pos_ < text_.size() && (text_[pos_] == '+' || text_[pos_] == '-')) ++pos_;
            while (pos_ < text_.size() && std::isdigit(static_cast<unsigned char>(text_[pos_]))) ++pos_;
        }
        std::string token = text_.substr(start, pos_ - start);
        if (token.empty() || token == "-") {
            if (err) *err = "Invalid number";
            return std::nullopt;
        }
        if (is_float) {
            return JsonValue(std::strtod(token.c_str(), nullptr));
        }
        return JsonValue(static_cast<int64_t>(std::strtoll(token.c_str(), nullptr, 10)));
    }

    const std::string& text_;
    size_t pos_ = 0;
};

} // namespace

bool JsonValue::as_bool(bool fallback) const {
    return is_bool() ? std::get<bool>(value_) : fallback;
}

int64_t JsonValue::as_int(int64_t fallback) const {
    if (is_int()) return std::get<int64_t>(value_);
    if (is_double()) return static_cast<int64_t>(std::get<double>(value_));
    return fallback;
}

double JsonValue::as_double(double fallback) const {
    if (is_double()) return std::get<double>(value_);
    if (is_int()) return static_cast<double>(std::get<int64_t>(value_));
    return fallback;
}

const std::string& JsonValue::as_string() const {
    return is_string() ? std::get<std::string>(value_) : kEmptyString;
}

const JsonValue::Array& JsonValue::as_array() const {
    return is_array() ? std::get<Array>(value_) : kEmptyArray;
}

const JsonValue::Object& JsonValue::as_object() const {
    return is_object() ? std::get<Object>(value_) : kEmptyObject;
}

JsonValue::Object& JsonValue::as_object_mut() {
    if (!is_object()) value_ = Object{};
    return std::get<Object>(value_);
}

JsonValue::Array& JsonValue::as_array_mut() {
    if (!is_array()) value_ = Array{};
    return std::get<Array>(value_);
}

const JsonValue* JsonValue::get(const std::string& key) const {
    if (!is_object()) return nullptr;
    const auto& obj = std::get<Object>(value_);
    auto it = obj.find(key);
    return it == obj.end() ? nullptr : &it->second;
}

std::string JsonValue::get_string(const std::string& key, const std::string& fallback) const {
    const auto* v = get(key);
    return (v && v->is_string()) ? v->as_string() : fallback;
}

int64_t JsonValue::get_int(const std::string& key, int64_t fallback) const {
    const auto* v = get(key);
    return (v && (v->is_int() || v->is_double())) ? v->as_int(fallback) : fallback;
}

bool JsonValue::get_bool(const std::string& key, bool fallback) const {
    const auto* v = get(key);
    return (v && v->is_bool()) ? v->as_bool(fallback) : fallback;
}

std::string JsonValue::dump(bool pretty, int indent) const {
    std::string out;
    if (is_null()) {
        return "null";
    }
    if (is_bool()) {
        return std::get<bool>(value_) ? "true" : "false";
    }
    if (is_int()) {
        return std::to_string(std::get<int64_t>(value_));
    }
    if (is_double()) {
        std::ostringstream oss;
        oss << std::setprecision(15) << std::get<double>(value_);
        return oss.str();
    }
    if (is_string()) {
        append_escaped(out, std::get<std::string>(value_));
        return out;
    }
    if (is_array()) {
        const auto& arr = std::get<Array>(value_);
        if (arr.empty()) return "[]";
        out.push_back('[');
        if (pretty) out.push_back('\n');
        for (size_t i = 0; i < arr.size(); ++i) {
            if (pretty) out.append(static_cast<size_t>(indent + 2), ' ');
            out += arr[i].dump(pretty, indent + 2);
            if (i + 1 < arr.size()) out.push_back(',');
            if (pretty) out.push_back('\n');
        }
        if (pretty) out.append(static_cast<size_t>(indent), ' ');
        out.push_back(']');
        return out;
    }
    const auto& obj = std::get<Object>(value_);
    if (obj.empty()) return "{}";
    out.push_back('{');
    if (pretty) out.push_back('\n');
    size_t i = 0;
    for (const auto& [k, v] : obj) {
        if (pretty) out.append(static_cast<size_t>(indent + 2), ' ');
        append_escaped(out, k);
        out += pretty ? ": " : ":";
        out += v.dump(pretty, indent + 2);
        if (++i < obj.size()) out.push_back(',');
        if (pretty) out.push_back('\n');
    }
    if (pretty) out.append(static_cast<size_t>(indent), ' ');
    out.push_back('}');
    return out;
}

std::optional<JsonValue> JsonValue::parse(const std::string& text, std::string* error_out) {
    Parser parser(text);
    return parser.parse_root(error_out);
}

} // namespace neo

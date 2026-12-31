#pragma once

#include <cstdint>
#include <map>
#include <optional>
#include <string>
#include <variant>
#include <vector>

namespace neo {

class JsonValue {
public:
    using Array = std::vector<JsonValue>;
    using Object = std::map<std::string, JsonValue>;
    using Storage = std::variant<std::nullptr_t, bool, int64_t, double, std::string, Array, Object>;

    JsonValue() : value_(nullptr) {}
    JsonValue(std::nullptr_t) : value_(nullptr) {}
    JsonValue(bool b) : value_(b) {}
    JsonValue(int v) : value_(static_cast<int64_t>(v)) {}
    JsonValue(int64_t v) : value_(v) {}
    JsonValue(double v) : value_(v) {}
    JsonValue(std::string s) : value_(std::move(s)) {}
    JsonValue(const char* s) : value_(std::string(s)) {}
    JsonValue(Array a) : value_(std::move(a)) {}
    JsonValue(Object o) : value_(std::move(o)) {}

    [[nodiscard]] bool is_null() const { return std::holds_alternative<std::nullptr_t>(value_); }
    [[nodiscard]] bool is_bool() const { return std::holds_alternative<bool>(value_); }
    [[nodiscard]] bool is_int() const { return std::holds_alternative<int64_t>(value_); }
    [[nodiscard]] bool is_double() const { return std::holds_alternative<double>(value_); }
    [[nodiscard]] bool is_string() const { return std::holds_alternative<std::string>(value_); }
    [[nodiscard]] bool is_array() const { return std::holds_alternative<Array>(value_); }
    [[nodiscard]] bool is_object() const { return std::holds_alternative<Object>(value_); }

    [[nodiscard]] bool as_bool(bool fallback = false) const;
    [[nodiscard]] int64_t as_int(int64_t fallback = 0) const;
    [[nodiscard]] double as_double(double fallback = 0.0) const;
    [[nodiscard]] const std::string& as_string() const;
    [[nodiscard]] const Array& as_array() const;
    [[nodiscard]] const Object& as_object() const;
    [[nodiscard]] Object& as_object_mut();
    [[nodiscard]] Array& as_array_mut();

    [[nodiscard]] const JsonValue* get(const std::string& key) const;
    [[nodiscard]] std::string get_string(const std::string& key, const std::string& fallback = "") const;
    [[nodiscard]] int64_t get_int(const std::string& key, int64_t fallback = 0) const;
    [[nodiscard]] bool get_bool(const std::string& key, bool fallback = false) const;

    [[nodiscard]] std::string dump(bool pretty = false, int indent = 0) const;
    static std::optional<JsonValue> parse(const std::string& text, std::string* error_out = nullptr);

private:
    Storage value_;
};

} // namespace neo

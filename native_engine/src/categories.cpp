#include "ndm_categories.hpp"

#include <algorithm>
#include <cctype>
#include <fstream>
#include <sstream>
#include <stdexcept>

namespace ndm {
namespace {
std::string escape_json(const std::string& value) {
    std::ostringstream out;
    for (const unsigned char c : value) {
        switch (c) {
            case '"': out << "\\\""; break;
            case '\\': out << "\\\\"; break;
            case '\b': out << "\\b"; break;
            case '\f': out << "\\f"; break;
            case '\n': out << "\\n"; break;
            case '\r': out << "\\r"; break;
            case '\t': out << "\\t"; break;
            default: if (c < 0x20) out << "?"; else out << static_cast<char>(c);
        }
    }
    return out.str();
}
class JsonReader {
public:
    explicit JsonReader(std::string data) : data_(std::move(data)) {}
    std::vector<Category> categories() {
        std::vector<Category> result;
        expect('['); whitespace();
        if (take(']')) return result;
        while (true) {
            result.push_back(category());
            whitespace();
            if (take(']')) return result;
            expect(',');
        }
    }
private:
    void whitespace() { while (pos_ < data_.size() && std::isspace(static_cast<unsigned char>(data_[pos_]))) ++pos_; }
    bool take(char c) { whitespace(); if (pos_ < data_.size() && data_[pos_] == c) { ++pos_; return true; } return false; }
    void expect(char c) { if (!take(c)) throw std::runtime_error("invalid category JSON"); }
    std::string string() {
        expect('"'); std::string result;
        while (pos_ < data_.size()) {
            const char c = data_[pos_++];
            if (c == '"') return result;
            if (c != '\\') { result.push_back(c); continue; }
            if (pos_ >= data_.size()) break;
            const char escaped = data_[pos_++];
            switch (escaped) {
                case '"': case '\\': case '/': result.push_back(escaped); break;
                case 'b': result.push_back('\b'); break;
                case 'f': result.push_back('\f'); break;
                case 'n': result.push_back('\n'); break;
                case 'r': result.push_back('\r'); break;
                case 't': result.push_back('\t'); break;
                case 'u': if (pos_ + 4 <= data_.size()) pos_ += 4; else throw std::runtime_error("invalid JSON unicode escape"); result.push_back('?'); break;
                default: throw std::runtime_error("invalid JSON string escape");
            }
        }
        throw std::runtime_error("unterminated JSON string");
    }
    int64_t integer() {
        whitespace();
        const auto start = pos_;
        if (pos_ < data_.size() && data_[pos_] == '-') ++pos_;
        while (pos_ < data_.size() && std::isdigit(static_cast<unsigned char>(data_[pos_]))) ++pos_;
        if (start == pos_) throw std::runtime_error("invalid category JSON number");
        return std::stoll(data_.substr(start, pos_ - start));
    }
    bool boolean() {
        whitespace();
        if (data_.compare(pos_, 4, "true") == 0) { pos_ += 4; return true; }
        if (data_.compare(pos_, 5, "false") == 0) { pos_ += 5; return false; }
        throw std::runtime_error("invalid category JSON boolean");
    }
    std::vector<std::string> strings() {
        std::vector<std::string> result; expect('['); whitespace();
        if (take(']')) return result;
        while (true) { result.push_back(string()); if (take(']')) return result; expect(','); }
    }
    std::vector<int64_t> integers() {
        std::vector<int64_t> result; expect('['); whitespace();
        if (take(']')) return result;
        while (true) { result.push_back(integer()); if (take(']')) return result; expect(','); }
    }
    Category category() {
        Category result; expect('{'); whitespace();
        if (take('}')) return result;
        while (true) {
            const auto key = string(); expect(':');
            if (key == "id") result.id = integer();
            else if (key == "name") result.name = string();
            else if (key == "icon") result.icon = string();
            else if (key == "path") result.path = string();
            else if (key == "usePath") result.use_path = boolean();
            else if (key == "acceptedFileTypes") result.accepted_file_types = strings();
            else if (key == "acceptedUrlPatterns") result.accepted_url_patterns = strings();
            else if (key == "items") result.items = integers();
            else throw std::runtime_error("unknown category JSON field");
            if (take('}')) return result;
            expect(',');
        }
    }
    std::string data_;
    size_t pos_ = 0;
};
std::string serialize(const std::vector<Category>& categories) {
    std::ostringstream out;
    out << '[';
    for (size_t i = 0; i < categories.size(); ++i) {
        const auto& c = categories[i];
        if (i) out << ',';
        out << "{\"id\":" << c.id << ",\"name\":\"" << escape_json(c.name)
            << "\",\"icon\":\"" << escape_json(c.icon) << "\",\"path\":\"" << escape_json(c.path)
            << "\",\"usePath\":" << (c.use_path ? "true" : "false") << ",\"acceptedFileTypes\":[";
        for (size_t j = 0; j < c.accepted_file_types.size(); ++j) { if (j) out << ','; out << '"' << escape_json(c.accepted_file_types[j]) << '"'; }
        out << "],\"acceptedUrlPatterns\":[";
        for (size_t j = 0; j < c.accepted_url_patterns.size(); ++j) { if (j) out << ','; out << '"' << escape_json(c.accepted_url_patterns[j]) << '"'; }
        out << "],\"items\":[";
        for (size_t j = 0; j < c.items.size(); ++j) { if (j) out << ','; out << c.items[j]; }
        out << "]}";
    }
    out << ']';
    return out.str();
}
std::string lower(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
}

std::vector<Category> parse_categories_json(const std::string& json) { return JsonReader(json).categories(); }
std::string serialize_categories_json(const std::vector<Category>& categories) { return serialize(categories); }
bool Category::accept_file_name(const std::string& file_name) const {
    if (accepted_file_types.empty()) return true;
    const auto candidate = lower(file_name);
    return std::any_of(accepted_file_types.begin(), accepted_file_types.end(), [&](const auto& type) {
        const auto suffix = "." + lower(type);
        return candidate.size() >= suffix.size() && candidate.compare(candidate.size() - suffix.size(), suffix.size(), suffix) == 0;
    });
}
bool Category::accept_url(const std::string& url) const {
    return accepted_url_patterns.empty() || std::any_of(accepted_url_patterns.begin(), accepted_url_patterns.end(), [&](const auto& pattern) {
        return ndm_wildcard_match(url.c_str(), pattern.c_str()) == 1;
    });
}
void Category::add_items(const std::vector<int64_t>& ids) {
    for (const auto id : ids) if (std::find(items.begin(), items.end(), id) == items.end()) items.push_back(id);
}
void CategoryFileStorage::set_categories(const std::vector<Category>& categories) {
    const auto data = serialize(categories);
    std::lock_guard<std::mutex> lock(mutex_);
    const auto parent = file_.parent_path();
    std::error_code ec;
    if (!parent.empty()) std::filesystem::create_directories(parent, ec);
    if (ec || ndm_atomic_write_file(file_.c_str(), reinterpret_cast<const uint8_t*>(data.data()), data.size()) != 0)
        throw std::runtime_error("could not persist category list");
}
std::vector<Category> CategoryFileStorage::get_categories() const {
    std::lock_guard<std::mutex> lock(mutex_);
    std::ifstream input(file_, std::ios::binary);
    if (!input) return {};
    std::ostringstream data; data << input.rdbuf();
    return parse_categories_json(data.str());
}
bool CategoryFileStorage::categories_set() const { std::error_code ec; return std::filesystem::is_regular_file(file_, ec) && !ec; }
void InMemoryCategoryStorage::set_categories(const std::vector<Category>& categories) { std::lock_guard<std::mutex> lock(mutex_); categories_ = categories; }
std::vector<Category> InMemoryCategoryStorage::get_categories() const { std::lock_guard<std::mutex> lock(mutex_); return categories_; }

CategoryManager::CategoryManager(std::shared_ptr<CategoryStorage> storage, DefaultCategories defaults, ItemProvider items)
    : storage_(std::move(storage)), defaults_(std::move(defaults)), item_provider_(std::move(items)) {
    if (!storage_ || !defaults_) throw std::invalid_argument("category manager needs storage and defaults");
}
void CategoryManager::boot() {
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (booted_) return;
        booted_ = true;
    }
    auto values = storage_->categories_set() ? storage_->get_categories() : defaults_();
    { std::lock_guard<std::mutex> lock(mutex_); categories_ = std::move(values); }
    for (const auto& category : categories()) prepare_path(category);
    if (item_provider_) {
        const auto items = item_provider_();
        auto_add_items(items);
    }
    storage_->set_categories(categories());
}
void CategoryManager::reset() {
    auto values = defaults_();
    { std::lock_guard<std::mutex> lock(mutex_); categories_ = std::move(values); for (const auto& c : categories_) prepare_path(c); }
    if (item_provider_) auto_add_items(item_provider_());
    std::lock_guard<std::mutex> lock(mutex_); storage_->set_categories(categories_);
}
std::vector<Category> CategoryManager::categories() const { std::lock_guard<std::mutex> lock(mutex_); return categories_; }
void CategoryManager::set_categories(std::vector<Category> categories) {
    { std::lock_guard<std::mutex> lock(mutex_); categories_ = std::move(categories); }
    if (booted_) storage_->set_categories(this->categories());
}
std::optional<Category> CategoryManager::by_id(int64_t id) const { std::lock_guard<std::mutex> lock(mutex_); const auto it = std::find_if(categories_.begin(), categories_.end(), [id](const auto& c) { return c.id == id; }); return it == categories_.end() ? std::nullopt : std::optional<Category>(*it); }
std::optional<Category> CategoryManager::by_type(const std::string& extension) const { std::lock_guard<std::mutex> lock(mutex_); for (const auto& c : categories_) if (std::any_of(c.accepted_file_types.begin(), c.accepted_file_types.end(), [&](const auto& value) { return lower(value) == lower(extension); })) return c; return std::nullopt; }
std::optional<Category> CategoryManager::by_file_name(const std::string& file_name) const { std::lock_guard<std::mutex> lock(mutex_); for (const auto& c : categories_) if (c.accept_file_name(file_name)) return c; return std::nullopt; }
std::optional<Category> CategoryManager::by_item(const CategoryItem& item) const {
    auto values = categories();
    values.erase(std::remove_if(values.begin(), values.end(), [](const auto& c) { return !c.has_filters(); }), values.end());
    values.erase(std::remove_if(values.begin(), values.end(), [&](const auto& c) { return !c.accept_file_name(item.file_name) || !c.accept_url(item.url); }), values.end());
    std::stable_sort(values.begin(), values.end(), [](const auto& a, const auto& b) {
        if (a.has_url_patterns() != b.has_url_patterns()) return a.has_url_patterns();
        if (a.accepted_url_patterns.size() != b.accepted_url_patterns.size()) return a.accepted_url_patterns.size() < b.accepted_url_patterns.size();
        if (a.has_file_types() != b.has_file_types()) return a.has_file_types();
        return a.accepted_file_types.size() < b.accepted_file_types.size();
    });
    return values.empty() ? std::nullopt : std::optional<Category>(values.front());
}
std::optional<Category> CategoryManager::by_download_id(int64_t id) const { std::lock_guard<std::mutex> lock(mutex_); for (const auto& c : categories_) if (std::find(c.items.begin(), c.items.end(), id) != c.items.end()) return c; return std::nullopt; }
void CategoryManager::delete_category(int64_t id) { auto values = categories(); std::erase_if(values, [id](const auto& c) { return c.id == id; }); set_categories(std::move(values)); }
int64_t CategoryManager::add_custom_category(Category category) {
    if (category.id != -1) throw std::invalid_argument("custom category must use id -1");
    auto values = categories();
    int64_t id = default_category_end_id;
    for (const auto& item : values) id = std::max(id, item.id);
    category.id = id + 1;
    prepare_path(category);
    values.push_back(category);
    set_categories(std::move(values));
    return category.id;
}
bool CategoryManager::update_category(Category category) {
    auto values = categories();
    const auto it = std::find_if(values.begin(), values.end(), [&](const auto& current) { return current.id == category.id; });
    if (it == values.end()) return false;
    *it = category;
    prepare_path(category);
    set_categories(std::move(values));
    return true;
}
void CategoryManager::add_items(int64_t category_id, const std::vector<int64_t>& ids) {
    auto values = categories();
    for (auto& c : values) std::erase_if(c.items, [&](int64_t current) { return std::find(ids.begin(), ids.end(), current) != ids.end(); });
    for (auto& c : values) if (c.id == category_id) c.add_items(ids);
    set_categories(std::move(values));
}
void CategoryManager::remove_items(const std::vector<int64_t>& ids) {
    auto values = categories();
    for (auto& c : values) std::erase_if(c.items, [&](int64_t current) { return std::find(ids.begin(), ids.end(), current) != ids.end(); });
    set_categories(std::move(values));
}
void CategoryManager::auto_add_items(const std::vector<CategoryItemWithId>& items) {
    std::vector<std::pair<int64_t, int64_t>> assignments;
    for (const auto& item : items) if (const auto category = by_item(item)) assignments.emplace_back(category->id, item.id);
    for (const auto& [category_id, item_id] : assignments) add_items(category_id, {item_id});
}
bool CategoryManager::path_belongs_to_category(const std::string& folder) const { std::lock_guard<std::mutex> lock(mutex_); return std::any_of(categories_.begin(), categories_.end(), [&](const auto& c) { return c.download_path() == std::optional<std::string>(folder); }); }
void CategoryManager::update_paths_for_default_folder(const std::filesystem::path& previous, const std::filesystem::path& current) {
    auto old_root = std::filesystem::absolute(previous).lexically_normal();
    auto new_root = std::filesystem::absolute(current).lexically_normal();
    auto values = categories();
    for (auto& category : values) {
        const auto path = std::filesystem::absolute(category.path).lexically_normal();
        auto old_it = old_root.begin(), path_it = path.begin();
        while (old_it != old_root.end() && path_it != path.end() && *old_it == *path_it) { ++old_it; ++path_it; }
        if (old_it == old_root.end()) {
            std::filesystem::path relative;
            for (; path_it != path.end(); ++path_it) relative /= *path_it;
            category.path = (new_root / relative).string();
        }
    }
    set_categories(std::move(values));
}
bool CategoryManager::reorder(size_t index, int32_t delta) {
    auto values = categories();
    const auto target = static_cast<int64_t>(index) + delta;
    if (index >= values.size() || target < 0 || target >= static_cast<int64_t>(values.size())) return false;
    std::iter_swap(values.begin() + static_cast<std::ptrdiff_t>(index), values.begin() + target);
    set_categories(std::move(values));
    return true;
}
void CategoryManager::prepare_path(const Category& category) const {
    const auto path = category.download_path();
    if (!path) return;
    std::error_code ec;
    std::filesystem::create_directories(*path, ec);
}

std::vector<CategoryItemWithId> DownloadManagerCategoryItemProvider::get_all() const {
    std::vector<CategoryItemWithId> result;
    for (const auto& item : manager_.download_list()) {
        CategoryItemWithId value;
        value.id = item->id;
        value.file_name = item->name;
        value.url = item->link();
        result.push_back(std::move(value));
    }
    return result;
}
std::vector<Category> DefaultCategories::get_default_categories() const {
    if (!default_folder_) throw std::logic_error("default download folder provider is not set");
    auto icon = [this](const std::string& name) {
        const auto it = icons_.find(name);
        if (it == icons_.end() || it->second.empty()) throw std::invalid_argument("missing default category icon URI: " + name);
        return it->second;
    };
    auto path = [this](const std::string& folder) { return (std::filesystem::path(default_folder_()) / folder).string(); };
    const std::vector<std::pair<std::string, std::vector<std::string>>> definitions = {
        {"Compressed", {"zip","rar","7z","tar","gz","bz2","xz","iso","dmg","tgz"}},
        {"Programs", {"apk","exe","msi","bat","sh","jar","app","deb","rpm","bin"}},
        {"Videos", {"mp4","avi","mkv","mov","wmv","flv","webm","m4v","3gp","mpeg","ts"}},
        {"Music", {"mp3","wav","aac","flac","ogg","aiff","wma","m4a"}},
        {"Pictures", {"jpg","jpeg","png","gif","bmp","tiff","tif","svg","webp","heic","ico","raw","psd"}},
        {"Documents", {"doc","docx","pdf","txt","rtf","odt","xls","xlsx","ppt","pptx","csv","epub","pages"}},
    };
    const std::vector<std::string> icon_names = {"zipFile","applicationFile","videoFile","musicFile","pictureFile","documentFile"};
    std::vector<Category> result;
    for (size_t i = 0; i < definitions.size(); ++i) {
        Category category;
        category.id = static_cast<int64_t>(i);
        category.name = definitions[i].first;
        category.path = path(definitions[i].first);
        category.icon = icon(icon_names[i]);
        category.accepted_file_types = definitions[i].second;
        result.push_back(std::move(category));
    }
    return result;
}
std::optional<Category> DefaultCategories::category_of_file_name(const std::string& name) const {
    const auto values = get_default_categories();
    const auto it = std::find_if(values.begin(), values.end(), [&](const auto& category) { return category.accept_file_name(name); });
    return it == values.end() ? std::nullopt : std::optional<Category>(*it);
}
bool DefaultCategories::is_default(const std::vector<Category>& categories) const {
    auto actual = categories;
    for (auto& category : actual) category.items.clear();
    const auto expected = get_default_categories();
    if (actual.size() != expected.size()) return false;
    for (size_t i = 0; i < actual.size(); ++i) {
        const auto& a = actual[i]; const auto& b = expected[i];
        if (a.id != b.id || a.name != b.name || a.icon != b.icon || a.path != b.path || a.use_path != b.use_path ||
            a.accepted_file_types != b.accepted_file_types || a.accepted_url_patterns != b.accepted_url_patterns || !a.items.empty()) return false;
    }
    return true;
}

} // namespace ndm

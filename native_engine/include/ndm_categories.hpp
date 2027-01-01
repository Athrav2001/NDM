#pragma once

#include "ndm_engine.h"
#include "ndm_manager.hpp"

#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace ndm {

struct CategoryItem { std::string file_name, url; };
struct CategoryItemWithId final : CategoryItem { int64_t id = -1; };
struct CategorySelectionMode {
    enum class Kind : int32_t { Auto, Fixed };
    Kind kind = Kind::Auto;
    int64_t category_id = -1;
    static CategorySelectionMode automatic() { return {}; }
    static CategorySelectionMode fixed(int64_t id) { return {Kind::Fixed, id}; }
};
struct Category {
    int64_t id = -1;
    std::string name, icon, path;
    bool use_path = true;
    std::vector<std::string> accepted_file_types, accepted_url_patterns;
    std::vector<int64_t> items;
    bool has_file_types() const noexcept { return !accepted_file_types.empty(); }
    bool has_url_patterns() const noexcept { return !accepted_url_patterns.empty(); }
    bool has_filters() const noexcept { return has_file_types() || has_url_patterns(); }
    bool accept_file_name(const std::string& file_name) const;
    bool accept_url(const std::string& url) const;
    std::optional<std::string> download_path() const { return use_path ? std::optional<std::string>(path) : std::nullopt; }
    void add_items(const std::vector<int64_t>& ids);
};
std::vector<Category> parse_categories_json(const std::string& json);
std::string serialize_categories_json(const std::vector<Category>& categories);

class CategoryStorage {
public:
    virtual ~CategoryStorage() = default;
    virtual void set_categories(const std::vector<Category>& categories) = 0;
    virtual std::vector<Category> get_categories() const = 0;
    virtual bool categories_set() const = 0;
};
class InMemoryCategoryStorage final : public CategoryStorage {
public:
    void set_categories(const std::vector<Category>& categories) override;
    std::vector<Category> get_categories() const override;
    bool categories_set() const override { return true; }
private:
    mutable std::mutex mutex_;
    std::vector<Category> categories_;
};
class CategoryFileStorage final : public CategoryStorage {
public:
    explicit CategoryFileStorage(std::filesystem::path file) : file_(std::move(file)) {}
    void set_categories(const std::vector<Category>& categories) override;
    std::vector<Category> get_categories() const override;
    bool categories_set() const override;
private:
    std::filesystem::path file_;
    mutable std::mutex mutex_;
};

class CategoryManager {
public:
    using DefaultCategories = std::function<std::vector<Category>()>;
    using ItemProvider = std::function<std::vector<CategoryItemWithId>()>;
    CategoryManager(std::shared_ptr<CategoryStorage> storage, DefaultCategories defaults, ItemProvider items = {});
    void boot();
    void reset();
    std::vector<Category> categories() const;
    void set_categories(std::vector<Category> categories);
    std::optional<Category> by_id(int64_t id) const;
    std::optional<Category> by_type(const std::string& extension) const;
    std::optional<Category> by_file_name(const std::string& file_name) const;
    std::optional<Category> by_item(const CategoryItem& item) const;
    std::optional<Category> by_download_id(int64_t id) const;
    void delete_category(int64_t id);
    int64_t add_custom_category(Category category);
    bool update_category(Category category);
    void add_items(int64_t category_id, const std::vector<int64_t>& ids);
    void remove_items(const std::vector<int64_t>& ids);
    void auto_add_items(const std::vector<CategoryItemWithId>& items);
    bool path_belongs_to_category(const std::string& folder) const;
    void update_paths_for_default_folder(const std::filesystem::path& previous, const std::filesystem::path& current);
    bool reorder(size_t index, int32_t delta);
    static constexpr int64_t default_category_end_id = 100;
private:
    void prepare_path(const Category& category) const;
    std::shared_ptr<CategoryStorage> storage_;
    DefaultCategories defaults_;
    ItemProvider item_provider_;
    mutable std::mutex mutex_;
    std::vector<Category> categories_;
    bool booted_ = false;
};

class ICategoryItemProvider {
public:
    virtual ~ICategoryItemProvider() = default;
    virtual std::vector<CategoryItemWithId> get_all() const = 0;
};
class DownloadManagerCategoryItemProvider final : public ICategoryItemProvider {
public:
    explicit DownloadManagerCategoryItemProvider(const DownloadManager& manager) : manager_(manager) {}
    std::vector<CategoryItemWithId> get_all() const override;
private:
    const DownloadManager& manager_;
};
class DefaultCategories {
public:
    using IconUris = std::map<std::string, std::string>;
    DefaultCategories(IconUris icons, std::function<std::string()> default_folder)
        : icons_(std::move(icons)), default_folder_(std::move(default_folder)) {}
    std::vector<Category> get_default_categories() const;
    std::optional<Category> category_of_file_name(const std::string& name) const;
    bool is_default(const std::vector<Category>& categories) const;
private:
    IconUris icons_;
    std::function<std::string()> default_folder_;
};

struct PerHostSettingsItem {
    std::string host;
    std::optional<std::string> username, password, user_agent;
    std::optional<int32_t> thread_count;
    std::optional<int64_t> speed_limit;
};

} // namespace ndm

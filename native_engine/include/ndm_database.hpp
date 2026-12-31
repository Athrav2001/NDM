#pragma once

#include "ndm_parts.hpp"
#include "ndm_engine.h"

#include <algorithm>
#include <cstdint>
#include <functional>
#include <mutex>
#include <optional>
#include <shared_mutex>
#include <stdexcept>
#include <unordered_map>
#include <utility>
#include <vector>

namespace ndm {

template<class Item, class Id = int64_t>
class MemoryDownloadListDatabase {
public:
    std::vector<Item> get_all() const {
        std::shared_lock lock(mutex_);
        std::vector<Item> result;
        result.reserve(items_.size());
        for (const auto& [id, item] : items_) { (void)id; result.push_back(item); }
        std::sort(result.begin(), result.end(), [](const Item& a, const Item& b) { return a.id < b.id; });
        return result;
    }
    std::optional<Item> get(Id id) const {
        std::shared_lock lock(mutex_);
        const auto it = items_.find(id);
        return it == items_.end() ? std::nullopt : std::optional<Item>(it->second);
    }
    bool add(Item item) {
        std::unique_lock lock(mutex_);
        return items_.emplace(item.id, std::move(item)).second;
    }
    bool update(Item item) {
        std::unique_lock lock(mutex_);
        const auto it = items_.find(item.id);
        if (it == items_.end()) return false;
        it->second = std::move(item);
        return true;
    }
    bool remove(Id id) {
        std::unique_lock lock(mutex_);
        return items_.erase(id) != 0;
    }
    Id last_id() const {
        std::shared_lock lock(mutex_);
        Id result = static_cast<Id>(-1);
        for (const auto& [id, item] : items_) { (void)item; result = std::max(result, id); }
        return result;
    }
private:
    mutable std::shared_mutex mutex_;
    std::unordered_map<Id, Item> items_;
};

class MemoryPartStateDatabase {
public:
    std::optional<Parts> get(int64_t id) const { std::shared_lock lock(mutex_); const auto it=parts_.find(id); return it==parts_.end()?std::nullopt:std::optional<Parts>(it->second); }
    void set(int64_t id, Parts parts) { std::unique_lock lock(mutex_); parts_[id]=std::move(parts); }
    bool remove(int64_t id) { std::unique_lock lock(mutex_); return parts_.erase(id)!=0; }
    void clear() { std::unique_lock lock(mutex_); parts_.clear(); }
private:
    mutable std::shared_mutex mutex_;
    std::unordered_map<int64_t, Parts> parts_;
};

template<class Model>
class PersistedModelAccess {
public:
    using Load = std::function<Model()>;
    using Save = std::function<void(const Model&)>;
    PersistedModelAccess(Load load, Save save) : load_(std::move(load)), save_(std::move(save)) {
        if (!load_ || !save_) throw std::invalid_argument("persisted model needs load/save callbacks");
    }
    Model get() { std::lock_guard lock(mutex_); if (!cached_) cached_=load_(); return *cached_; }
    void set(Model model) { std::lock_guard lock(mutex_); if (cached_ && *cached_ == model) return; save_(model); cached_=std::move(model); }
    template<class Update> void update(Update update) { auto model=get(); set(update(std::move(model))); }
private:
    std::mutex mutex_;
    std::optional<Model> cached_;
    Load load_;
    Save save_;
};

} // namespace ndm

extern "C" {
NDM_API int32_t ndm_db_write_record(const char* folder, int64_t id, const uint8_t* data, size_t length);
NDM_API int64_t ndm_db_read_record(const char* folder, int64_t id, uint8_t* out, size_t capacity);
NDM_API int32_t ndm_db_remove_record(const char* folder, int64_t id);
NDM_API int32_t ndm_db_list_ids(const char* folder, int64_t* ids, int32_t capacity);
NDM_API int64_t ndm_db_last_id(const char* folder);
}

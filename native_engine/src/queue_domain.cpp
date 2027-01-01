#include "ndm_queue.hpp"
#include "ndm_engine.h"

#include <climits>
#include <ctime>

namespace ndm {
DownloadQueue::DownloadQueue(QueueModel model, StartItem start_item, StopItem stop_item, Event event)
    : model_(std::move(model)), start_item_(std::move(start_item)), stop_item_(std::move(stop_item)), event_(std::move(event)) {
    if (model_.max_concurrent <= 0) model_.max_concurrent = INT32_MAX;
}
QueueModel DownloadQueue::model() const { std::lock_guard<std::mutex> lock(mutex_); return model_; }
bool DownloadQueue::add(int64_t id) {
    if (id < 0) return false;
    std::vector<int64_t> starts;
    { std::lock_guard<std::mutex> lock(mutex_); if (active_items_.contains(id) || std::find(model_.items.begin(), model_.items.end(), id) != model_.items.end()) return false; model_.items.push_back(id); pump_locked(starts); }
    for (auto item : starts) if (start_item_) start_item_(item);
    return true;
}
bool DownloadQueue::remove(int64_t id) {
    std::vector<int64_t> stops;
    { std::lock_guard<std::mutex> lock(mutex_); const auto before = model_.items.size(); std::erase(model_.items, id); trimmed_items_.erase(id); if (active_items_.erase(id)) stops.push_back(id); if (before == model_.items.size() && stops.empty()) return false; }
    for (auto item : stops) if (stop_item_) stop_item_(item);
    return true;
}
bool DownloadQueue::move(int64_t id, int32_t offset) {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = std::find(model_.items.begin(), model_.items.end(), id);
    if (it == model_.items.end()) return false;
    const auto target = std::distance(model_.items.begin(), it) + offset;
    if (target < 0 || target >= static_cast<int64_t>(model_.items.size())) return false;
    const auto value = *it; model_.items.erase(it); model_.items.insert(model_.items.begin() + target, value); return true;
}
void DownloadQueue::pump_locked(std::vector<int64_t>& starts) {
    if (!active_) return;
    while (active_items_.size() < static_cast<size_t>(model_.max_concurrent) && !model_.items.empty()) {
        const auto id = model_.items.front(); model_.items.pop_front();
        if (active_items_.insert(id).second) starts.push_back(id);
    }
}
void DownloadQueue::trim_locked(std::vector<int64_t>& stops) {
    while (active_items_.size() > static_cast<size_t>(model_.max_concurrent)) {
        const auto it = active_items_.begin();
        const int64_t id = *it; active_items_.erase(it); trimmed_items_.insert(id); model_.items.push_front(id); stops.push_back(id);
    }
}
void DownloadQueue::set_max_concurrent(int32_t value) {
    std::vector<int64_t> starts, stops;
    { std::lock_guard<std::mutex> lock(mutex_); model_.max_concurrent = value <= 0 ? INT32_MAX : value; trim_locked(stops); pump_locked(starts); }
    for (auto id : stops) if (stop_item_) stop_item_(id);
    for (auto id : starts) if (start_item_) start_item_(id);
}
void DownloadQueue::configure_schedule(bool start_enabled, bool end_enabled, int32_t days_mask,
    int32_t start_hour, int32_t start_minute, int32_t end_hour, int32_t end_minute) {
    std::lock_guard<std::mutex> lock(mutex_);
    model_.start_enabled = start_enabled;
    model_.end_enabled = end_enabled;
    model_.days_mask = days_mask & 0x7f;
    model_.start_hour = std::clamp(start_hour, 0, 23);
    model_.start_minute = std::clamp(start_minute, 0, 59);
    model_.end_hour = std::clamp(end_hour, 0, 23);
    model_.end_minute = std::clamp(end_minute, 0, 59);
}
void DownloadQueue::start() {
    std::vector<int64_t> starts;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        active_ = true;
        trimmed_items_.clear();
        pump_locked(starts);
        if (model_.items.empty() && active_items_.empty() && model_.stop_on_empty) {
            active_ = false;
        }
    }
    for (auto id : starts) if (start_item_) start_item_(id);
}
void DownloadQueue::stop() {
    std::vector<int64_t> stops;
    { std::lock_guard<std::mutex> lock(mutex_); active_ = false; for (auto id : active_items_) { stops.push_back(id); model_.items.push_front(id); } active_items_.clear(); trimmed_items_.clear(); }
    for (auto id : stops) if (stop_item_) stop_item_(id);
}
void DownloadQueue::on_started(int64_t) {}
void DownloadQueue::on_finished(int64_t id) {
    std::vector<int64_t> starts; bool became_empty = false;
    { std::lock_guard<std::mutex> lock(mutex_); active_items_.erase(id); trimmed_items_.erase(id); std::erase(model_.items,id); pump_locked(starts); if (model_.items.empty() && active_items_.empty()) { became_empty=true; if (model_.stop_on_empty) active_=false; } }
    for (auto item : starts) if (start_item_) start_item_(item);
    if (became_empty && event_) event_({QueueEventType::BecameEmpty,model_.id,false});
}
void DownloadQueue::on_canceled(int64_t id, bool was_trimmed) {
    std::vector<int64_t> starts;
    { std::lock_guard<std::mutex> lock(mutex_); active_items_.erase(id); if (was_trimmed || trimmed_items_.erase(id)) model_.items.push_front(id); else std::erase(model_.items,id); pump_locked(starts); }
    for (auto item : starts) if (start_item_) start_item_(item);
}
void DownloadQueue::check_schedule(int64_t now_ms) {
    int64_t start_time = -1, end_time = -1, queue_id = -1;
    { std::lock_guard<std::mutex> lock(mutex_); queue_id=model_.id; if (model_.start_enabled) start_time=ndm_schedule_next_epoch_ms(now_ms-60000,model_.days_mask,model_.start_hour,model_.start_minute); if (model_.end_enabled) end_time=ndm_schedule_next_epoch_ms(now_ms-60000,model_.days_mask,model_.end_hour,model_.end_minute); }
    if (start_time >= 0 && start_time <= now_ms) { bool fire=false; {std::lock_guard<std::mutex> lock(mutex_);fire=last_start_occurrence_!=start_time;last_start_occurrence_=start_time;} if(fire){const bool was=active(); start(); if(event_) event_({QueueEventType::StartTimeReached,queue_id,was});} }
    if (end_time >= 0 && end_time <= now_ms) { bool fire=false; {std::lock_guard<std::mutex> lock(mutex_);fire=last_end_occurrence_!=end_time;last_end_occurrence_=end_time;} if(fire){const bool was=active(); stop(); if(event_) event_({QueueEventType::EndTimeReached,queue_id,was});} }
}
bool DownloadQueue::active() const { std::lock_guard<std::mutex> lock(mutex_); return active_; }
size_t DownloadQueue::active_count() const { std::lock_guard<std::mutex> lock(mutex_); return active_items_.size(); }

ManualDownloadQueue::ManualDownloadQueue(Resume resume, Pause pause) : resume_(std::move(resume)), pause_(std::move(pause)) {}
void ManualDownloadQueue::pump(std::vector<int64_t>& starts) { while (active_.size() < static_cast<size_t>(max_concurrent_) && !queue_.empty()) { auto id=queue_.front(); queue_.pop_front(); if(active_.insert(id).second) starts.push_back(id); } }
void ManualDownloadQueue::set_max_concurrent(int32_t value) { std::vector<int64_t> starts,stops; { std::lock_guard<std::mutex> lock(mutex_); max_concurrent_=value<=0?INT32_MAX:value; while(active_.size()>static_cast<size_t>(max_concurrent_)){auto it=active_.begin();queue_.push_front(*it);stops.push_back(*it);active_.erase(it);}pump(starts);} for(auto id:stops)if(pause_)pause_(id);for(auto id:starts)if(resume_)resume_(id); }
bool ManualDownloadQueue::enqueue(int64_t id) { std::vector<int64_t> starts; {std::lock_guard<std::mutex> lock(mutex_);if(active_.contains(id)||std::find(queue_.begin(),queue_.end(),id)!=queue_.end())return false;queue_.push_back(id);pump(starts);}for(auto item:starts)if(resume_)resume_(item);return true; }
void ManualDownloadQueue::remove(int64_t id) { std::lock_guard<std::mutex> lock(mutex_);std::erase(queue_,id);active_.erase(id); }
void ManualDownloadQueue::started(int64_t id) { std::lock_guard<std::mutex> lock(mutex_);active_.insert(id);std::erase(queue_,id); }
void ManualDownloadQueue::finished(int64_t id) { std::vector<int64_t> starts;{std::lock_guard<std::mutex> lock(mutex_);active_.erase(id);std::erase(queue_,id);pump(starts);}for(auto item:starts)if(resume_)resume_(item); }
bool ManualDownloadQueue::move(const std::vector<int64_t>& ids, int32_t offset) {
    if (offset == 0) return false;
    std::lock_guard<std::mutex> lock(mutex_);
    std::vector<size_t> indexes;
    for (const auto id : ids) {
        const auto it = std::find(queue_.begin(), queue_.end(), id);
        if (it != queue_.end()) indexes.push_back(static_cast<size_t>(std::distance(queue_.begin(), it)));
    }
    std::sort(indexes.begin(), indexes.end());
    indexes.erase(std::unique(indexes.begin(), indexes.end()), indexes.end());
    if (offset < 0) std::reverse(indexes.begin(), indexes.end());
    bool changed = false;
    for (const auto index : indexes) {
        const auto target = static_cast<int64_t>(index) + offset;
        if (target < 0 || target >= static_cast<int64_t>(queue_.size())) continue;
        std::iter_swap(queue_.begin() + static_cast<std::ptrdiff_t>(index), queue_.begin() + target);
        changed = true;
    }
    return changed;
}
bool ManualDownloadQueue::swap_orders(size_t from, size_t to) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (from >= queue_.size() || to >= queue_.size()) return false;
    std::iter_swap(queue_.begin() + static_cast<std::ptrdiff_t>(from), queue_.begin() + static_cast<std::ptrdiff_t>(to));
    return true;
}
int64_t ManualDownloadQueue::item_at(size_t order) const { std::lock_guard<std::mutex> lock(mutex_); return order < queue_.size() ? queue_[order] : -1; }
int32_t ManualDownloadQueue::order_of(int64_t id) const {
    std::lock_guard<std::mutex> lock(mutex_);
    const auto it = std::find(queue_.begin(), queue_.end(), id);
    return it == queue_.end() ? -1 : static_cast<int32_t>(std::distance(queue_.begin(), it));
}
void ManualDownloadQueue::clear() { std::lock_guard<std::mutex> lock(mutex_); queue_.clear(); active_.clear(); }
void ManualDownloadQueue::pause(int64_t id) { { std::lock_guard<std::mutex> lock(mutex_); std::erase(queue_, id); active_.erase(id); } if (pause_) pause_(id); }
std::vector<int64_t> ManualDownloadQueue::pending() const { std::lock_guard<std::mutex> lock(mutex_);return {queue_.begin(),queue_.end()}; }

int64_t ScheduleTimes::nearest_start(int64_t now_epoch_ms) const {
    return enabled_start ? ndm_schedule_next_epoch_ms(now_epoch_ms, days_mask, start_hour, start_minute) : -1;
}
int64_t ScheduleTimes::nearest_end(int64_t now_epoch_ms) const {
    return enabled_end ? ndm_schedule_next_epoch_ms(now_epoch_ms, days_mask, end_hour, end_minute) : -1;
}

QueueManager::QueueManager(StartItem start_item, StopItem stop_item, Event event)
    : start_item_(std::move(start_item)), stop_item_(std::move(stop_item)), event_(std::move(event)) {}
std::shared_ptr<DownloadQueue> QueueManager::create(QueueModel model) {
    return std::make_shared<DownloadQueue>(std::move(model), start_item_, stop_item_, [this](const QueueEvent& event) { dispatch(event); });
}
void QueueManager::dispatch(const QueueEvent& event) {
    std::vector<Event> listeners;
    { std::lock_guard<std::mutex> lock(mutex_); for (const auto& [token, listener] : listeners_) { (void)token; listeners.push_back(listener); } }
    if (event_) event_(event);
    for (const auto& listener : listeners) listener(event);
}
uint64_t QueueManager::subscribe(Event listener) {
    if (!listener) return 0;
    std::lock_guard<std::mutex> lock(mutex_);
    const auto token = next_listener_++;
    listeners_[token] = std::move(listener);
    return token;
}
void QueueManager::unsubscribe(uint64_t token) { std::lock_guard<std::mutex> lock(mutex_); listeners_.erase(token); }
bool QueueManager::boot(std::vector<QueueModel> persisted) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (booted_) return false;
    queues_.clear();
    bool has_main = false;
    for (auto& model : persisted) {
        has_main = has_main || model.id == 0;
        if (model.id >= next_id_ && model.id < INT64_MAX) next_id_ = model.id + 1;
        queues_.push_back(create(std::move(model)));
    }
    if (!has_main) {
        QueueModel main;
        main.id = 0;
        main.name = "Main";
        queues_.insert(queues_.begin(), create(std::move(main)));
    }
    booted_ = true;
    return true;
}
std::shared_ptr<DownloadQueue> QueueManager::add_queue(std::string name) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!booted_ || next_id_ == INT64_MAX) return {};
    QueueModel model;
    model.id = next_id_++;
    model.name = std::move(name);
    auto queue = create(std::move(model));
    queues_.push_back(queue);
    return queue;
}
bool QueueManager::delete_queue(int64_t id) {
    if (id == 0) return false;
    std::shared_ptr<DownloadQueue> removed;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        const auto it = std::find_if(queues_.begin(), queues_.end(), [id](const auto& queue) { return queue->model().id == id; });
        if (it == queues_.end()) return false;
        removed = *it;
        queues_.erase(it);
    }
    // Stopping may synchronously emit queue events back through dispatch(), which
    // takes mutex_. Never invoke the queue while holding the manager lock.
    removed->stop();
    return true;
}
std::shared_ptr<DownloadQueue> QueueManager::find(int64_t id) const {
    std::lock_guard<std::mutex> lock(mutex_);
    const auto it = std::find_if(queues_.begin(), queues_.end(), [id](const auto& queue) { return queue->model().id == id; });
    return it == queues_.end() ? std::shared_ptr<DownloadQueue>{} : *it;
}
std::shared_ptr<DownloadQueue> QueueManager::main_queue() const { return find(0); }
std::vector<std::shared_ptr<DownloadQueue>> QueueManager::queues() const { std::lock_guard<std::mutex> lock(mutex_); return queues_; }
std::optional<int64_t> QueueManager::find_item_queue(int64_t item_id) const {
    for (const auto& queue : queues()) {
        const auto model = queue->model();
        if (std::find(model.items.begin(), model.items.end(), item_id) != model.items.end()) return model.id;
    }
    return std::nullopt;
}
bool QueueManager::add_to_queue(int64_t queue_id, int64_t item_id) {
    auto target = find(queue_id);
    if (!target) target = main_queue();
    if (!target) return false;
    if (const auto existing = find_item_queue(item_id)) {
        if (*existing == target->model().id) return true;
        if (auto prior = find(*existing)) prior->remove(item_id);
    }
    return target->add(item_id);
}
bool QueueManager::clear_queue(int64_t queue_id) {
    auto queue = find(queue_id);
    if (!queue) return false;
    const auto model = queue->model();
    for (const auto id : model.items) queue->remove(id);
    return true;
}
} // namespace ndm

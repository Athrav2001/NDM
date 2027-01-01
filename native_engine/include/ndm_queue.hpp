#pragma once

#include <algorithm>
#include <cstdint>
#include <deque>
#include <functional>
#include <map>
#include <mutex>
#include <memory>
#include <optional>
#include <string>
#include <unordered_set>
#include <vector>

namespace ndm {
enum class QueueEventType : int32_t { StartTimeReached, EndTimeReached, BecameEmpty };
struct QueueEvent { QueueEventType type; int64_t queue_id; bool was_active; };
struct QueueModel {
    int64_t id = 0;
    std::string name = "Main";
    int32_t max_concurrent = 2;
    std::deque<int64_t> items;
    bool stop_on_empty = false;
    int32_t days_mask = 0x7f;
    int32_t start_hour = 2, start_minute = 30;
    int32_t end_hour = 7, end_minute = 30;
    bool start_enabled = false, end_enabled = false;
};

class DownloadQueue {
public:
    using StartItem = std::function<void(int64_t)>;
    using StopItem = std::function<void(int64_t)>;
    using Event = std::function<void(const QueueEvent&)>;
    DownloadQueue(QueueModel model, StartItem start_item, StopItem stop_item, Event event);
    QueueModel model() const;
    bool add(int64_t item_id);
    bool remove(int64_t item_id);
    bool move(int64_t item_id, int32_t offset);
    void set_max_concurrent(int32_t value);
    void configure_schedule(bool start_enabled, bool end_enabled, int32_t days_mask,
        int32_t start_hour, int32_t start_minute, int32_t end_hour, int32_t end_minute);
    void start();
    void stop();
    void on_started(int64_t item_id);
    void on_finished(int64_t item_id);
    void on_canceled(int64_t item_id, bool was_trimmed);
    void check_schedule(int64_t now_ms);
    bool active() const;
    size_t active_count() const;
private:
    void pump_locked(std::vector<int64_t>& to_start);
    void trim_locked(std::vector<int64_t>& to_stop);
    mutable std::mutex mutex_;
    QueueModel model_;
    std::unordered_set<int64_t> active_items_;
    std::unordered_set<int64_t> trimmed_items_;
    bool active_ = false;
    StartItem start_item_;
    StopItem stop_item_;
    Event event_;
    int64_t last_start_occurrence_ = -1, last_end_occurrence_ = -1;
};

class ManualDownloadQueue {
public:
    using Resume = std::function<void(int64_t)>;
    using Pause = std::function<void(int64_t)>;
    explicit ManualDownloadQueue(Resume resume, Pause pause);
    void set_max_concurrent(int32_t value);
    bool enqueue(int64_t id);
    void remove(int64_t id);
    void started(int64_t id);
    void finished(int64_t id);
    bool move(const std::vector<int64_t>& ids, int32_t offset);
    bool swap_orders(size_t from, size_t to);
    int64_t item_at(size_t order) const;
    int32_t order_of(int64_t id) const;
    void clear();
    bool resume(int64_t id) { return enqueue(id); }
    void pause(int64_t id);
    std::vector<int64_t> pending() const;
private:
    void pump(std::vector<int64_t>& starts);
    mutable std::mutex mutex_;
    int32_t max_concurrent_ = INT32_MAX;
    std::deque<int64_t> queue_;
    std::unordered_set<int64_t> active_;
    Resume resume_;
    Pause pause_;
};

struct ScheduleTimes {
    int32_t days_mask = 0x7f;
    int32_t start_hour = 2, start_minute = 30;
    int32_t end_hour = 7, end_minute = 30;
    bool enabled_start = false, enabled_end = false;
    int64_t nearest_start(int64_t now_epoch_ms) const;
    int64_t nearest_end(int64_t now_epoch_ms) const;
};

class QueueManager {
public:
    using StartItem = DownloadQueue::StartItem;
    using StopItem = DownloadQueue::StopItem;
    using Event = DownloadQueue::Event;
    explicit QueueManager(StartItem start_item, StopItem stop_item, Event event = {});
    bool boot(std::vector<QueueModel> persisted = {});
    std::shared_ptr<DownloadQueue> add_queue(std::string name);
    bool delete_queue(int64_t id);
    std::shared_ptr<DownloadQueue> find(int64_t id) const;
    std::shared_ptr<DownloadQueue> main_queue() const;
    std::vector<std::shared_ptr<DownloadQueue>> queues() const;
    std::optional<int64_t> find_item_queue(int64_t item_id) const;
    bool add_to_queue(int64_t queue_id, int64_t item_id);
    bool clear_queue(int64_t queue_id);
    uint64_t subscribe(Event listener);
    void unsubscribe(uint64_t token);
private:
    void dispatch(const QueueEvent& event);
    std::shared_ptr<DownloadQueue> create(QueueModel model);
    mutable std::mutex mutex_;
    std::vector<std::shared_ptr<DownloadQueue>> queues_;
    StartItem start_item_;
    StopItem stop_item_;
    Event event_;
    int64_t next_id_ = 11;
    bool booted_ = false;
    std::map<uint64_t, Event> listeners_;
    uint64_t next_listener_ = 1;
};
} // namespace ndm

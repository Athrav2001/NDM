#include "ndm_engine.h"

#include <algorithm>
#include <deque>
#include <mutex>
#include <unordered_map>
#include <unordered_set>
#include <ctime>
#include <sstream>
#include <string>
#include <vector>

namespace {
struct QueueState {
    std::deque<int64_t> pending;
    std::unordered_set<int64_t> active;
    int32_t max_active = 1;
    bool running = true;
};
std::mutex g_queue_mutex;
std::unordered_map<int64_t, QueueState> g_queues;
std::unordered_map<int64_t, int64_t> g_item_queue;
}

extern "C" {

NDM_API int32_t ndm_queue_add(int64_t queue_id, int64_t download_id) {
    if (queue_id < 0 || download_id < 0) return -1;
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    auto existing = g_item_queue.find(download_id);
    if (existing != g_item_queue.end() && existing->second != queue_id) {
        auto old = g_queues.find(existing->second);
        if (old != g_queues.end()) {
            std::erase(old->second.pending, download_id);
            old->second.active.erase(download_id);
        }
    }
    auto& queue = g_queues[queue_id];
    if (queue.active.contains(download_id) ||
        std::find(queue.pending.begin(), queue.pending.end(), download_id) != queue.pending.end()) return 0;
    queue.pending.push_back(download_id);
    g_item_queue[download_id] = queue_id;
    return 1;
}

NDM_API int32_t ndm_queue_remove(int64_t queue_id, int64_t download_id) {
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    auto it = g_queues.find(queue_id);
    if (it == g_queues.end()) return 0;
    auto& q = it->second;
    const auto before = q.pending.size();
    std::erase(q.pending, download_id);
    const bool pending_removed = before != q.pending.size();
    const bool active_removed = q.active.erase(download_id) != 0;
    if (pending_removed || active_removed) g_item_queue.erase(download_id);
    return pending_removed || active_removed ? 1 : 0;
}

NDM_API int32_t ndm_queue_move(int64_t queue_id, int64_t download_id, int32_t offset) {
    if (offset == 0) return 0;
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    auto it = g_queues.find(queue_id);
    if (it == g_queues.end()) return 0;
    auto& items = it->second.pending;
    const auto pos = std::find(items.begin(), items.end(), download_id);
    if (pos == items.end()) return 0;
    const auto index = static_cast<int64_t>(std::distance(items.begin(), pos));
    const auto target = index + offset;
    if (target < 0 || target >= static_cast<int64_t>(items.size())) return 0;
    const int64_t value = *pos;
    items.erase(pos);
    items.insert(items.begin() + target, value);
    return 1;
}

NDM_API int64_t ndm_queue_start_next(int64_t queue_id, int32_t max_active) {
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    auto& q = g_queues[queue_id];
    q.max_active = max_active <= 0 ? INT32_MAX : max_active;
    if (!q.running || q.active.size() >= static_cast<size_t>(q.max_active) || q.pending.empty()) return -1;
    const int64_t id = q.pending.front();
    q.pending.pop_front();
    q.active.insert(id);
    return id;
}

NDM_API int32_t ndm_queue_finish(int64_t queue_id, int64_t download_id) {
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    auto it = g_queues.find(queue_id);
    if (it == g_queues.end()) return 0;
    const bool removed = it->second.active.erase(download_id) != 0;
    if (removed) g_item_queue.erase(download_id);
    return removed ? 1 : 0;
}

NDM_API int32_t ndm_queue_set_running(int64_t queue_id, int32_t running) {
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    auto& q = g_queues[queue_id];
    q.running = running != 0;
    return q.running ? 1 : 0;
}

NDM_API int32_t ndm_queue_active_count(int64_t queue_id) {
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    const auto it = g_queues.find(queue_id);
    return it == g_queues.end() ? 0 : static_cast<int32_t>(it->second.active.size());
}

NDM_API int32_t ndm_queue_item_count(int64_t queue_id) {
    std::lock_guard<std::mutex> lock(g_queue_mutex);
    const auto it = g_queues.find(queue_id);
    return it == g_queues.end() ? 0 : static_cast<int32_t>(it->second.pending.size() + it->second.active.size());
}

NDM_API int32_t ndm_queue_save_snapshot(const char* path, int64_t queue_id, int32_t max_active, int32_t running, const int64_t* ids, int32_t count) {
    if (!path || !*path || queue_id < 0 || count < 0 || (count > 0 && !ids)) return -1;
    std::ostringstream data;
    data << "NDMQ1\n" << queue_id << '\n' << max_active << '\n' << (running != 0) << '\n' << count << '\n';
    for (int32_t i = 0; i < count; ++i) {
        if (ids[i] < 0) return -2;
        data << ids[i] << '\n';
    }
    const std::string text = data.str();
    return ndm_atomic_write_file(path, reinterpret_cast<const uint8_t*>(text.data()), text.size());
}

NDM_API int32_t ndm_queue_load_snapshot(const char* path, int64_t* queue_id, int32_t* max_active, int32_t* running, int64_t* ids, int32_t capacity) {
    if (!path || !queue_id || !max_active || !running || capacity < 0 || (capacity > 0 && !ids)) return -1;
    const int64_t length = ndm_file_size_bytes(path);
    if (length <= 0 || length > 16 * 1024 * 1024) return -2;
    std::vector<uint8_t> bytes(static_cast<size_t>(length));
    const int64_t read = ndm_read_file(path, bytes.data(), bytes.size());
    if (read < 0) return -3;
    std::istringstream input(std::string(reinterpret_cast<const char*>(bytes.data()), static_cast<size_t>(read)));
    std::string magic; int32_t active = 0, is_running = 0, count = 0; int64_t id = -1;
    if (!std::getline(input, magic) || magic != "NDMQ1" || !(input >> id >> active >> is_running >> count) || id < 0 || count < 0) return -4;
    if (count > capacity) return -5;
    for (int32_t i = 0; i < count; ++i) if (!(input >> ids[i]) || ids[i] < 0) return -6;
    *queue_id = id; *max_active = active; *running = is_running != 0;
    return count;
}

NDM_API int64_t ndm_schedule_next_epoch_ms(int64_t now_epoch_ms, int32_t days_mask, int32_t hour, int32_t minute) {
    if (days_mask <= 0 || (days_mask & ~0x7f) != 0 || hour < 0 || hour > 23 || minute < 0 || minute > 59) return -1;
    const int64_t now_seconds = now_epoch_ms / 1000;
    const std::time_t now_time = static_cast<std::time_t>(now_seconds);
    std::tm local{};
    if (!localtime_r(&now_time, &local)) return -2;
    for (int day_offset = 0; day_offset <= 7; ++day_offset) {
        std::tm candidate = local;
        candidate.tm_mday += day_offset;
        candidate.tm_hour = hour;
        candidate.tm_min = minute;
        candidate.tm_sec = 0;
        candidate.tm_isdst = -1;
        const int sunday_index = (local.tm_wday + day_offset) % 7;
        const int monday_index = (sunday_index + 6) % 7;
        if ((days_mask & (1 << monday_index)) == 0) continue;
        const std::time_t epoch = std::mktime(&candidate);
        if (epoch >= 0 && static_cast<int64_t>(epoch) * 1000 > now_epoch_ms) return static_cast<int64_t>(epoch) * 1000;
    }
    return -3;
}

} // extern "C"

#include "ndm_engine.h"

#include <algorithm>
#include <chrono>
#include <deque>
#include <mutex>
#include <unordered_map>
#include <unordered_set>

namespace {

std::mutex g_scheduler_mutex;
std::unordered_set<int64_t> g_active_downloads;
std::deque<int64_t> g_pending_downloads;
int32_t g_max_active = 0;
std::unordered_map<int64_t, std::chrono::steady_clock::time_point> g_next_allowed;
std::unordered_map<int64_t, int32_t> g_retry_attempts;

bool has_capacity() {
    return g_max_active <= 0 ||
           g_active_downloads.size() < static_cast<size_t>(g_max_active);
}

int64_t promote_pending() {
    if (!has_capacity()) return -1;
    while (!g_pending_downloads.empty()) {
        const int64_t id = g_pending_downloads.front();
        g_pending_downloads.pop_front();
        if (g_active_downloads.insert(id).second) return id;
    }
    return -1;
}

} // namespace

extern "C" {

NDM_API int32_t ndm_scheduler_start(int64_t download_id, int32_t max_active) {
    if (download_id < 0) return -1;
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    g_max_active = max_active;
    if (g_active_downloads.contains(download_id)) return 1;
    if (std::find(g_pending_downloads.begin(), g_pending_downloads.end(), download_id) !=
        g_pending_downloads.end()) {
        return 0;
    }
    if (has_capacity()) {
        g_retry_attempts[download_id] = 0;
        g_next_allowed.erase(download_id);
        g_active_downloads.insert(download_id);
        return 1;
    }
    g_retry_attempts[download_id] = 0;
    g_pending_downloads.push_back(download_id);
    return 0;
}

NDM_API int64_t ndm_scheduler_finish(int64_t download_id) {
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    if (g_active_downloads.erase(download_id) == 0) return -1;
    g_retry_attempts.erase(download_id);
    g_next_allowed.erase(download_id);
    return promote_pending();
}

NDM_API int32_t ndm_scheduler_cancel(int64_t download_id, int64_t* promoted_id) {
    if (promoted_id) *promoted_id = -1;
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    auto pending = std::find(g_pending_downloads.begin(), g_pending_downloads.end(), download_id);
    if (pending != g_pending_downloads.end()) {
        g_pending_downloads.erase(pending);
        g_retry_attempts.erase(download_id);
        g_next_allowed.erase(download_id);
        return 0;
    }
    if (g_active_downloads.erase(download_id) == 0) return -1;
    g_retry_attempts.erase(download_id);
    g_next_allowed.erase(download_id);
    if (promoted_id) *promoted_id = promote_pending();
    return 1;
}

NDM_API int32_t ndm_scheduler_is_active(int64_t download_id) {
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    return g_active_downloads.contains(download_id) ? 1 : 0;
}

NDM_API int32_t ndm_scheduler_active_count(void) {
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    return static_cast<int32_t>(g_active_downloads.size());
}

NDM_API int32_t ndm_scheduler_clear_pending(void) {
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    const auto count = static_cast<int32_t>(g_pending_downloads.size());
    g_pending_downloads.clear();
    return count;
}

NDM_API int32_t ndm_speed_limit_delay_ms(
    int64_t download_id,
    int64_t chunk_bytes,
    int64_t limit_bps
) {
    if (download_id < 0 || chunk_bytes <= 0 || limit_bps <= 0) return 0;
    using Clock = std::chrono::steady_clock;
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    const auto now = Clock::now();
    auto& next = g_next_allowed[download_id];
    const auto delay = next > now
        ? std::chrono::duration_cast<std::chrono::milliseconds>(next - now).count()
        : 0;
    const auto start = next > now ? next : now;
    const auto millis = static_cast<int64_t>(
        (static_cast<long double>(chunk_bytes) * 1000.0L) /
        static_cast<long double>(limit_bps));
    const auto duration = std::chrono::milliseconds(std::max<int64_t>(1, millis));
    next = start + duration;
    return static_cast<int32_t>(std::clamp<int64_t>(delay, 0, 60'000));
}

NDM_API void ndm_speed_limit_reset(int64_t download_id) {
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    g_next_allowed.erase(download_id);
}

NDM_API int32_t ndm_retry_next_delay_ms(int64_t download_id, int32_t max_retries) {
    if (download_id < 0) return -1;
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    auto& attempt = g_retry_attempts[download_id];
    const int32_t delay = ndm_calc_retry_delay_ms(attempt, max_retries);
    if (delay >= 0) ++attempt;
    return delay;
}

NDM_API void ndm_retry_reset(int64_t download_id) {
    std::lock_guard<std::mutex> lock(g_scheduler_mutex);
    g_retry_attempts.erase(download_id);
}

NDM_API int64_t ndm_effective_speed_limit_bps(int32_t item_limit_kb, int32_t global_limit_kb) {
    const int32_t item = std::max<int32_t>(0, item_limit_kb);
    const int32_t global = std::max<int32_t>(0, global_limit_kb);
    int32_t effective = 0;
    if (item > 0 && global > 0) effective = std::min(item, global);
    else effective = item > 0 ? item : global;
    return static_cast<int64_t>(effective) * 1024;
}

} // extern "C"

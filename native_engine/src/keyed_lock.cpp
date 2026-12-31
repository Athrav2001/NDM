#include "ndm_engine.h"

#include <condition_variable>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>

namespace {
struct LockState { std::mutex mutex; std::condition_variable changed; bool busy = false; size_t users = 0; };
std::mutex g_map_mutex;
std::unordered_map<std::string, std::shared_ptr<LockState>> g_locks;
std::shared_ptr<LockState> get_lock(const std::string& key) {
    std::lock_guard<std::mutex> guard(g_map_mutex);
    auto& state = g_locks[key];
    if (!state) state = std::make_shared<LockState>();
    ++state->users;
    return state;
}
void release_user(const std::string& key, const std::shared_ptr<LockState>& state) {
    std::lock_guard<std::mutex> guard(g_map_mutex);
    if (--state->users == 0 && !state->busy) g_locks.erase(key);
}
}

extern "C" {
NDM_API int32_t ndm_keyed_lock_acquire(const char* raw_key) {
    if (!raw_key) return -1;
    const std::string key(raw_key);
    auto state = get_lock(key);
    std::unique_lock<std::mutex> lock(state->mutex);
    state->changed.wait(lock, [&] { return !state->busy; });
    state->busy = true;
    return 0;
}

NDM_API int32_t ndm_keyed_lock_release(const char* raw_key) {
    if (!raw_key) return -1;
    const std::string key(raw_key);
    std::shared_ptr<LockState> state;
    {
        std::lock_guard<std::mutex> guard(g_map_mutex);
        const auto it = g_locks.find(key);
        if (it == g_locks.end()) return -2;
        state = it->second;
    }
    { std::lock_guard<std::mutex> lock(state->mutex); if (!state->busy) return -2; state->busy = false; }
    state->changed.notify_one();
    release_user(key, state);
    return 0;
}
} // extern "C"

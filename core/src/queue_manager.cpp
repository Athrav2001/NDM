#include "neo/queue_manager.hpp"

#include <algorithm>

namespace neo {

QueueManager::QueueManager() {
    queues_["default"] = {};
}

void QueueManager::add_queue(const std::string& name) {
    if (name.empty()) return;
    std::lock_guard<std::mutex> lock(mutex_);
    queues_.try_emplace(name);
}

void QueueManager::remove_queue(const std::string& name) {
    if (name == "default") return;
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = queues_.find(name);
    if (it == queues_.end()) return;
    auto& def = queues_["default"];
    for (int64_t id : it->second) {
        def.push_back(id);
    }
    queues_.erase(it);
}

std::vector<std::string> QueueManager::queues() const {
    std::lock_guard<std::mutex> lock(mutex_);
    std::vector<std::string> out;
    out.reserve(queues_.size());
    for (const auto& [k, _] : queues_) out.push_back(k);
    return out;
}

void QueueManager::enqueue(const std::string& queue_name, int64_t download_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    std::string target = queue_name.empty() ? "default" : queue_name;
    auto& q = queues_[target];
    if (std::find(q.begin(), q.end(), download_id) == q.end()) {
        q.push_back(download_id);
    }
}

void QueueManager::remove_download(int64_t download_id) {
    std::lock_guard<std::mutex> lock(mutex_);
    for (auto& [_, q] : queues_) {
        q.erase(std::remove(q.begin(), q.end(), download_id), q.end());
    }
}

std::optional<int64_t> QueueManager::pop_next(const std::string& queue_name) {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = queues_.find(queue_name);
    if (it == queues_.end() || it->second.empty()) return std::nullopt;
    int64_t id = it->second.front();
    it->second.pop_front();
    return id;
}

std::vector<int64_t> QueueManager::items_in_queue(const std::string& queue_name) const {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = queues_.find(queue_name);
    if (it == queues_.end()) return {};
    return {it->second.begin(), it->second.end()};
}

} // namespace neo

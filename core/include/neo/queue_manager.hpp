#pragma once

#include "neo/types.hpp"
#include <cstdint>
#include <deque>
#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace neo {

// Manages named download queues (e.g. "default", "video", "docs") with FIFO ordering.
class QueueManager {
public:
    QueueManager();

    void add_queue(const std::string& name);
    void remove_queue(const std::string& name);
    [[nodiscard]] std::vector<std::string> queues() const;

    void enqueue(const std::string& queue_name, int64_t download_id);
    void remove_download(int64_t download_id);
    std::optional<int64_t> pop_next(const std::string& queue_name);
    [[nodiscard]] std::vector<int64_t> items_in_queue(const std::string& queue_name) const;

private:
    mutable std::mutex mutex_;
    std::map<std::string, std::deque<int64_t>> queues_;
};

} // namespace neo

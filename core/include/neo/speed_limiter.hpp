#pragma once

#include <atomic>
#include <chrono>
#include <cstdint>
#include <mutex>

namespace neo {

// Thread-safe token-bucket speed limiter supporting dynamic updates and cooperative cancellation.
class SpeedLimiter {
public:
    explicit SpeedLimiter(int64_t bytes_per_second = 0);

    void set_limit(int64_t bytes_per_second);
    [[nodiscard]] int64_t limit() const;

    // Blocks until `bytes` tokens are available or `cancel_flag` becomes true.
    // Returns false if canceled while waiting.
    bool acquire(int64_t bytes, const std::atomic<bool>* cancel_flag = nullptr);

private:
    std::atomic<int64_t> limit_bps_{0};
    std::mutex mutex_;
    double tokens_ = 0.0;
    std::chrono::steady_clock::time_point last_refill_;
};

} // namespace neo

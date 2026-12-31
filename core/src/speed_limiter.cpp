#include "neo/speed_limiter.hpp"

#include <algorithm>
#include <thread>

namespace neo {

SpeedLimiter::SpeedLimiter(int64_t bytes_per_second)
    : limit_bps_(std::max<int64_t>(0, bytes_per_second)),
      last_refill_(std::chrono::steady_clock::now()) {}

void SpeedLimiter::set_limit(int64_t bytes_per_second) {
    std::lock_guard<std::mutex> lock(mutex_);
    limit_bps_.store(std::max<int64_t>(0, bytes_per_second), std::memory_order_relaxed);
    tokens_ = 0.0;
    last_refill_ = std::chrono::steady_clock::now();
}

int64_t SpeedLimiter::limit() const {
    return limit_bps_.load(std::memory_order_relaxed);
}

bool SpeedLimiter::acquire(int64_t bytes, const std::atomic<bool>* cancel_flag) {
    if (bytes <= 0) return true;

    while (true) {
        if (cancel_flag && cancel_flag->load(std::memory_order_relaxed)) {
            return false;
        }

        int64_t bps = limit_bps_.load(std::memory_order_relaxed);
        if (bps <= 0) {
            return true;
        }

        double sleep_seconds = 0.0;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            auto now = std::chrono::steady_clock::now();
            double elapsed = std::chrono::duration<double>(now - last_refill_).count();
            last_refill_ = now;

            // Cap burst capacity to 1 second of traffic.
            tokens_ = std::min(static_cast<double>(bps), tokens_ + elapsed * static_cast<double>(bps));
            if (tokens_ >= static_cast<double>(bytes)) {
                tokens_ -= static_cast<double>(bytes);
                return true;
            }
            double deficit = static_cast<double>(bytes) - tokens_;
            sleep_seconds = deficit / static_cast<double>(bps);
        }

        // Sleep in small slices so pause/cancel responds immediately.
        auto slice = std::chrono::duration<double>(std::min(sleep_seconds, 0.05));
        std::this_thread::sleep_for(slice);
    }
}

} // namespace neo

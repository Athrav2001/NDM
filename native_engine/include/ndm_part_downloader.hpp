#pragma once

#include "ndm_parts.hpp"

#include <atomic>
#include <chrono>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace ndm {

struct PartResponse {
    int32_t http_code = 200;
    int64_t content_length = -1;
    bool has_content_range = false;
    int64_t range_start = -1;
    std::function<int64_t(uint8_t*, size_t)> read;
    std::function<void()> close;
};

class PartDownloader {
public:
    using Connect = std::function<PartResponse(int64_t, int64_t, bool)>;
    using Write = std::function<bool(const uint8_t*, size_t)>;
    using ReadLimit = std::function<int64_t(size_t)>;

    PartDownloader(RangedPart& part, Connect connect, Write write, ReadLimit read_limit = {}, int32_t max_tries = 10);
    virtual ~PartDownloader();
    PartDownloader(const PartDownloader&) = delete;
    PartDownloader& operator=(const PartDownloader&) = delete;

    bool start();
    void stop();
    void join();
    [[nodiscard]] PartStatus status() const noexcept;
    [[nodiscard]] bool active() const noexcept;
    [[nodiscard]] int32_t tries() const noexcept;
    [[nodiscard]] std::string last_error() const;

protected:
    virtual int64_t request_end() const;
    virtual bool should_continue_after_eof(int64_t total_read) const;
    virtual bool validate_response(const PartResponse& response, int64_t expected) const;
    void set_error(std::string message);

    RangedPart& part_;
    Connect connect_;
    Write write_;
    ReadLimit read_limit_;

private:
    void run();
    bool download_once(bool& needs_next_chunk);
    bool wait_or_stop();
    std::atomic<bool> stop_{false};
    std::atomic<bool> active_{false};
    std::atomic<PartStatus> status_{PartStatus::Idle};
    int32_t max_tries_;
    std::atomic<int32_t> tries_{0};
    mutable std::mutex error_mutex_;
    std::string last_error_;
    std::thread worker_;
    mutable std::mutex connection_mutex_;
    std::function<void()> active_close_;
};

class HttpPartDownloader final : public PartDownloader {
public:
    HttpPartDownloader(std::string url, RangedPart& part, Connect connect, Write write,
        bool strict_mode, ReadLimit read_limit = {}, int32_t max_tries = 10);
protected:
    int64_t request_end() const override;
    bool should_continue_after_eof(int64_t total_read) const override;
    bool validate_response(const PartResponse& response, int64_t expected) const override;
private:
    std::string url_;
    bool strict_mode_;
};

} // namespace ndm

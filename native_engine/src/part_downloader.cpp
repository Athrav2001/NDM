#include "ndm_part_downloader.hpp"
#include "ndm_engine.h"

#include <algorithm>
#include <array>
#include <exception>
#include <thread>

namespace ndm {

PartDownloader::PartDownloader(RangedPart& part, Connect connect, Write write, ReadLimit read_limit, int32_t max_tries)
    : part_(part), connect_(std::move(connect)), write_(std::move(write)), read_limit_(std::move(read_limit)), max_tries_(std::max(1, max_tries)) {
    if (!connect_ || !write_) throw std::invalid_argument("part downloader requires connect and write callbacks");
}
PartDownloader::~PartDownloader() { stop(); join(); }

bool PartDownloader::start() {
    bool expected = false;
    if (!active_.compare_exchange_strong(expected, true)) return false;
    stop_.store(false);
    tries_.store(0);
    {
        std::lock_guard<std::mutex> lock(error_mutex_);
        last_error_.clear();
    }
    if (worker_.joinable()) worker_.join();
    worker_ = std::thread(&PartDownloader::run, this);
    return true;
}
void PartDownloader::stop() {
    stop_.store(true);
    std::function<void()> close;
    { std::lock_guard<std::mutex> lock(connection_mutex_); close = active_close_; }
    if (close) { try { close(); } catch (...) {} }
}
void PartDownloader::join() { if (worker_.joinable()) worker_.join(); }
PartStatus PartDownloader::status() const noexcept { return status_.load(); }
bool PartDownloader::active() const noexcept { return active_.load(); }
int32_t PartDownloader::tries() const noexcept { return tries_.load(); }
std::string PartDownloader::last_error() const { std::lock_guard<std::mutex> lock(error_mutex_); return last_error_; }
int64_t PartDownloader::request_end() const { return part_.bounded ? part_.to : -1; }
bool PartDownloader::should_continue_after_eof(int64_t) const { return false; }
bool PartDownloader::validate_response(const PartResponse&, int64_t) const { return true; }
void PartDownloader::set_error(std::string message) { std::lock_guard<std::mutex> lock(error_mutex_); last_error_ = std::move(message); }
bool PartDownloader::wait_or_stop() {
    for (int i = 0; i < 10 && !stop_.load(); ++i) std::this_thread::sleep_for(std::chrono::milliseconds(100));
    return !stop_.load();
}

void PartDownloader::run() {
    try {
        while (!stop_.load()) {
            if (tries_.load() >= max_tries_) {
                set_error("Download is stopped because all parts exceeds max retries");
                status_.store(PartStatus::Canceled);
                break;
            }
            if (tries_.load() > 0 && !wait_or_stop()) break;
            bool needs_next = false;
            if (download_once(needs_next)) {
                tries_.store(0);
                if (needs_next) continue;
                if (part_.is_completed() || !part_.bounded) status_.store(PartStatus::Completed);
                else status_.store(PartStatus::Completed);
                break;
            }
            if (stop_.load()) break;
            tries_.fetch_add(1);
        }
    } catch (const std::exception& error) {
        set_error(error.what());
        status_.store(PartStatus::Canceled);
    } catch (...) {
        set_error("unknown native part downloader failure");
        status_.store(PartStatus::Canceled);
    }
    if (stop_.load() && status_.load() != PartStatus::Completed) status_.store(PartStatus::Canceled);
    active_.store(false);
}

bool PartDownloader::download_once(bool& needs_next_chunk) {
    needs_next_chunk = false;
    status_.store(PartStatus::Connecting);
    const int64_t end = request_end();
    PartResponse response = connect_(part_.current, end, part_.bounded);
    const auto close_response = [&] { if (response.close) response.close(); };
    { std::lock_guard<std::mutex> lock(connection_mutex_); active_close_ = response.close; }
    const auto clear_active = [&] { std::lock_guard<std::mutex> lock(connection_mutex_); active_close_ = {}; };
    if (response.http_code < 200 || response.http_code > 299) {
        set_error(std::to_string(response.http_code) + " | HTTP response error");
        close_response();
        clear_active();
        return false;
    }
    const int64_t expected = end < part_.current ? -1 : end - part_.current + 1;
    if (!validate_response(response, expected)) {
        set_error("Response Length not match for requested part");
        close_response();
        clear_active();
        return false;
    }
    if (!response.read) {
        set_error("connection has no readable source");
        close_response();
        clear_active();
        return false;
    }
    std::array<uint8_t, 64 * 1024> buffer{};
    int64_t total_read = 0;
    try {
        while (!stop_.load()) {
            int64_t allowance = part_.bounded ? part_.remaining_length() : static_cast<int64_t>(buffer.size());
            if (read_limit_) allowance = read_limit_(buffer.size());
            if (allowance <= 0) {
                close_response();
                clear_active();
                if (part_.is_completed()) { status_.store(PartStatus::Completed); return true; }
                set_error("part read boundary reached before completion");
                return false;
            }
            const size_t max_read = static_cast<size_t>(std::min<int64_t>(allowance, buffer.size()));
            const int64_t count = response.read(buffer.data(), max_read);
            if (count < 0) {
                close_response();
                clear_active();
                if (should_continue_after_eof(total_read)) { needs_next_chunk = true; return true; }
                clear_active();
                status_.store(PartStatus::Completed);
                return true;
            }
            if (count == 0) { set_error("part source returned zero bytes"); close_response(); clear_active(); return false; }
            if (!write_(buffer.data(), static_cast<size_t>(count))) { set_error("destination writer failed"); close_response(); clear_active(); return false; }
            part_.current += count;
            total_read += count;
            status_.store(PartStatus::ReceivingData);
        }
    } catch (...) {
        close_response();
        clear_active();
        throw;
    }
    close_response();
    clear_active();
    return false;
}

HttpPartDownloader::HttpPartDownloader(std::string url, RangedPart& part, Connect connect, Write write,
    bool strict_mode, ReadLimit read_limit, int32_t max_tries)
    : PartDownloader(part, std::move(connect), std::move(write), std::move(read_limit), max_tries),
      url_(std::move(url)), strict_mode_(strict_mode) {}

int64_t HttpPartDownloader::request_end() const {
    if (!part_.bounded) return -1;
    return ndm_googlevideo_chunk_end(url_.c_str(), part_.current, part_.to, 0);
}
bool HttpPartDownloader::should_continue_after_eof(int64_t total_read) const {
    return part_.bounded && !part_.is_completed() && total_read > 0;
}
bool HttpPartDownloader::validate_response(const PartResponse& response, int64_t expected) const {
    return ndm_part_validate_response(strict_mode_ ? 1 : 0, expected, response.content_length,
        response.has_content_range ? 1 : 0, response.range_start, part_.current) == 0;
}

} // namespace ndm

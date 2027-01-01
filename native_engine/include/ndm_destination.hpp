#pragma once

#include "ndm_database.hpp"
#include "ndm_engine.h"

#include <cstdint>
#include <filesystem>
#include <functional>
#include <map>
#include <mutex>
#include <string>
#include <vector>

namespace ndm {

class DestWriter {
public:
    DestWriter(int64_t id, std::string path, int64_t position, int64_t handle)
        : id_(id), path_(std::move(path)), position_(position), handle_(handle) {}
    ~DestWriter() { close(); }
    DestWriter(const DestWriter&) = delete;
    DestWriter& operator=(const DestWriter&) = delete;
    bool write(const uint8_t* data, size_t size) {
        if (handle_ <= 0 || (!data && size)) return false;
        const auto written = ndm_dest_writer_write(handle_, data, size);
        if (written >= 0) position_ += written;
        return written == static_cast<int64_t>(size);
    }
    bool flush() { return handle_ > 0 && ndm_dest_writer_flush(handle_) == 0; }
    void close() { if (handle_ > 0) { ndm_dest_writer_close(handle_); handle_ = -1; } }
    int64_t id() const noexcept { return id_; }
    int64_t position() const noexcept { return position_; }
    const std::string& path() const noexcept { return path_; }
private:
    int64_t id_;
    std::string path_;
    int64_t position_;
    int64_t handle_;
};

class DownloadDestination {
public:
    explicit DownloadDestination(std::string output_path) : output_path_(std::move(output_path)) {}
    virtual ~DownloadDestination() { close_all(); }
    virtual std::shared_ptr<DestWriter> get_writer(int64_t part_id, int64_t position, bool append) = 0;
    virtual bool prepare_file(int64_t length) = 0;
    virtual bool parts_valid(int64_t expected_size) const = 0;
    virtual bool assemble(const std::vector<int64_t>& part_ids, const std::vector<std::string>& names,
                          const std::function<void(int32_t)>& progress) = 0;
    virtual void cleanup() = 0;
    void on_part_completed(int64_t id) { close_part(id); }
    void on_part_cancelled(int64_t id) { close_part(id); }
    void close_part(int64_t id) {
        std::lock_guard<std::mutex> lock(mutex_);
        auto it = writers_.find(id);
        if (it != writers_.end()) { it->second->close(); writers_.erase(it); }
    }
    void flush() {
        std::lock_guard<std::mutex> lock(mutex_);
        for (auto& [id, writer] : writers_) { (void)id; writer->flush(); }
    }
    void close_all() {
        std::lock_guard<std::mutex> lock(mutex_);
        for (auto& [id, writer] : writers_) { (void)id; writer->close(); }
        writers_.clear();
    }
    const std::string& output_path() const noexcept { return output_path_; }
protected:
    std::string output_path_;
    mutable std::mutex mutex_;
    std::map<int64_t, std::shared_ptr<DestWriter>> writers_;
};

class SimpleDownloadDestination final : public DownloadDestination {
public:
    SimpleDownloadDestination(std::string output, int64_t download_id, bool append_part_extension)
        : DownloadDestination(std::move(output)), download_id_(download_id), append_part_extension_(append_part_extension) {}
    std::string file_to_write() const;
    bool prepare_file(int64_t length) override;
    std::shared_ptr<DestWriter> get_writer(int64_t part_id, int64_t position, bool append) override;
    bool parts_valid(int64_t expected_size) const override;
    bool assemble(const std::vector<int64_t>&, const std::vector<std::string>&,
                  const std::function<void(int32_t)>& progress) override;
    void cleanup() override;
private:
    int64_t download_id_;
    bool append_part_extension_;
    bool opened_ = false;
};

class SegmentedDownloadDestination final : public DownloadDestination {
public:
    SegmentedDownloadDestination(std::string output, std::string temp_dir)
        : DownloadDestination(std::move(output)), temp_dir_(std::move(temp_dir)) {}
    bool prepare_file(int64_t) override;
    std::shared_ptr<DestWriter> get_writer(int64_t part_id, int64_t position, bool append) override;
    bool parts_valid(int64_t) const override;
    bool assemble(const std::vector<int64_t>& part_ids, const std::vector<std::string>& names,
                  const std::function<void(int32_t)>& progress) override;
    void cleanup() override;
    std::string part_path(int64_t id) const;
private:
    std::string temp_dir_;
};

} // namespace ndm

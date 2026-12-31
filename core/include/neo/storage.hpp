#pragma once

#include "neo/types.hpp"
#include <cstdint>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace neo {

// Atomic transactional file saver: writes to a temp file and renames into place.
bool atomic_write_file(const std::string& path, const std::string& content);
bool read_entire_file(const std::string& path, std::string& out_content);

// Persistent JSON storage for download items, part states, and queue definitions.
class DownloadStorage {
public:
    explicit DownloadStorage(std::string base_dir);

    [[nodiscard]] const std::string& base_dir() const { return base_dir_; }

    bool save_downloads(const std::vector<DownloadItem>& items);
    std::vector<DownloadItem> load_downloads();

    bool save_parts(int64_t download_id, const std::vector<PartState>& parts);
    std::vector<PartState> load_parts(int64_t download_id);
    bool remove_parts(int64_t download_id);

    bool save_queues(const std::vector<std::string>& queue_names);
    std::vector<std::string> load_queues();

    bool save_next_id(int64_t next_id);
    int64_t load_next_id();

private:
    std::string downloads_path() const;
    std::string parts_path(int64_t download_id) const;
    std::string queues_path() const;
    std::string meta_path() const;

    std::string base_dir_;
    std::mutex mutex_;
};

} // namespace neo

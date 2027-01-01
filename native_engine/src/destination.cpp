#include "ndm_destination.hpp"

#include <filesystem>
#include <sstream>
#include <sys/stat.h>

namespace ndm {
namespace {
bool ensure_parent(const std::string& path) {
    std::error_code ec;
    const auto parent = std::filesystem::path(path).parent_path();
    if (parent.empty()) return true;
    std::filesystem::create_directories(parent, ec);
    return !ec;
}
int64_t regular_file_size(const std::string& path) {
    struct stat info{};
    return ::stat(path.c_str(), &info) == 0 && S_ISREG(info.st_mode) ? static_cast<int64_t>(info.st_size) : -1;
}
int64_t merge_paths(const std::string& destination, const std::vector<std::string>& paths,
                    const std::function<void(int32_t)>& progress) {
    if (progress) progress(0);
    std::ostringstream list;
    int64_t total = 0;
    for (const auto& path : paths) {
        if (regular_file_size(path) < 0) return -1;
        list << path << '\n';
        total += regular_file_size(path);
    }
    if (!ensure_parent(destination)) return -2;
    const auto written = ndm_merge_segment_files(destination.c_str(), list.str().c_str());
    if (written != total) return -3;
    if (progress) progress(100);
    return written;
}
}

std::string SimpleDownloadDestination::file_to_write() const {
    if (!append_part_extension_) return output_path_;
    char name[4096]{};
    const auto path = std::filesystem::path(output_path_);
    if (ndm_incomplete_part_filename(path.filename().string().c_str(), download_id_, name, sizeof(name)) != 0) return {};
    return (path.parent_path() / name).string();
}

bool SimpleDownloadDestination::prepare_file(int64_t length) {
    const auto path = file_to_write();
    if (path.empty() || !ensure_parent(path)) return false;
    const auto status = ndm_preallocate_file(path.c_str(), std::max<int64_t>(0, length));
    return status == 0;
}

std::shared_ptr<DestWriter> SimpleDownloadDestination::get_writer(int64_t part_id, int64_t position, bool append) {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = writers_.find(part_id);
    if (it != writers_.end()) return it->second;
    const auto path = file_to_write();
    int64_t handle = 0;
    if (ndm_dest_writer_open(path.c_str(), position, (!append && !opened_) ? 1 : 0, &handle) != 0) return {};
    opened_ = true;
    auto writer = std::make_shared<DestWriter>(part_id, path, position, handle);
    writers_[part_id] = writer;
    return writer;
}

bool SimpleDownloadDestination::parts_valid(int64_t expected_size) const {
    const auto size = regular_file_size(file_to_write());
    return size >= 0 && (expected_size < 0 || size == expected_size);
}

bool SimpleDownloadDestination::assemble(const std::vector<int64_t>&, const std::vector<std::string>&,
    const std::function<void(int32_t)>& progress) {
    close_all();
    if (!append_part_extension_) { if (progress) progress(100); return true; }
    const auto source = file_to_write();
    if (regular_file_size(source) < 0) return true;
    std::error_code ec;
    std::filesystem::rename(source, output_path_, ec);
    if (ec) return false;
    if (progress) progress(100);
    return true;
}

void SimpleDownloadDestination::cleanup() {
    close_all();
    if (append_part_extension_) { std::error_code ec; std::filesystem::remove(file_to_write(), ec); }
}

bool SegmentedDownloadDestination::prepare_file(int64_t) {
    std::error_code ec;
    std::filesystem::create_directories(temp_dir_, ec);
    return !ec;
}

std::string SegmentedDownloadDestination::part_path(int64_t id) const {
    return (std::filesystem::path(temp_dir_) / std::to_string(id)).string();
}

std::shared_ptr<DestWriter> SegmentedDownloadDestination::get_writer(int64_t part_id, int64_t position, bool append) {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = writers_.find(part_id);
    if (it != writers_.end()) return it->second;
    if (!prepare_file(0)) return {};
    const auto path = part_path(part_id);
    int64_t handle = 0;
    if (ndm_dest_writer_open(path.c_str(), position, append ? 0 : 1, &handle) != 0) return {};
    auto writer = std::make_shared<DestWriter>(part_id, path, position, handle);
    writers_[part_id] = writer;
    return writer;
}

bool SegmentedDownloadDestination::parts_valid(int64_t) const {
    std::error_code ec;
    return std::filesystem::is_directory(temp_dir_, ec) && !ec;
}

bool SegmentedDownloadDestination::assemble(const std::vector<int64_t>& part_ids, const std::vector<std::string>& names,
    const std::function<void(int32_t)>& progress) {
    close_all();
    if (!ensure_parent(output_path_)) return false;
    std::vector<std::string> paths;
    paths.reserve(part_ids.size());
    for (size_t i = 0; i < part_ids.size(); ++i) {
        paths.push_back(names.size() == part_ids.size()
            ? (std::filesystem::path(temp_dir_) / names[i]).string()
            : part_path(part_ids[i]));
    }
    return merge_paths(output_path_, paths, progress) >= 0;
}

void SegmentedDownloadDestination::cleanup() {
    close_all();
    std::error_code ec;
    std::filesystem::remove_all(temp_dir_, ec);
}
} // namespace ndm

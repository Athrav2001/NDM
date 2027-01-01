#pragma once

#include "ndm_download_item.hpp"

#include <functional>
#include <filesystem>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace ndm {

struct DownloadSettings {
    int32_t default_thread_count = 32;
    bool dynamic_part_creation_mode = true;
    bool use_server_last_modified_time = false;
    int64_t global_speed_limit = 0;
    bool use_sparse_file_allocation = true;
    int64_t min_part_size = 2048;
    int32_t max_download_retry_count = 0;
    bool append_extension_to_incomplete_downloads = false;
};
enum class OnDuplicateStrategy : int32_t { AddNumbered, OverrideDownload, Abort };
struct NewDownloadItemProps {
    std::shared_ptr<IDownloadItem> item;
    std::shared_ptr<DownloadJobExtraConfig> extra_config;
    OnDuplicateStrategy duplicate_strategy = OnDuplicateStrategy::AddNumbered;
    DownloadItemContext context;
};

enum class DownloadManagerEventType : int32_t {
    JobAdded, JobChanged, JobStarting, JobStarted, JobCompleted, JobCanceled, JobRemoved,
    JobResumed, JobPaused, JobFailed, JobProgress
};
struct DownloadManagerEvent {
    DownloadManagerEventType type;
    std::shared_ptr<IDownloadItem> item;
    DownloadItemContext context;
    std::string error;
};

class DownloadManagerMinimalControl {
public:
    using Listener = std::function<void(const DownloadManagerEvent&)>;
    virtual ~DownloadManagerMinimalControl() = default;
    virtual void start_job(int64_t id, DownloadItemContext context = {}) = 0;
    virtual void stop_job(int64_t id, DownloadItemContext context = {}) = 0;
    virtual bool can_activate_job(int64_t id) const = 0;
    virtual uint64_t subscribe(Listener listener) = 0;
    virtual void unsubscribe(uint64_t token) = 0;
};

class Downloader {
public:
    virtual ~Downloader() = default;
    virtual bool accept(const IDownloadItem& item) const noexcept = 0;
    virtual std::shared_ptr<DownloadJob> create_job(std::shared_ptr<IDownloadItem> item) const = 0;
    virtual std::string name() const = 0;
};
class CallbackDownloader final : public Downloader {
public:
    using Accept = std::function<bool(const IDownloadItem&)>;
    using Create = std::function<std::shared_ptr<DownloadJob>(std::shared_ptr<IDownloadItem>)>;
    CallbackDownloader(std::string name, Accept accept, Create create);
    bool accept(const IDownloadItem& item) const noexcept override;
    std::shared_ptr<DownloadJob> create_job(std::shared_ptr<IDownloadItem> item) const override;
    std::string name() const override { return name_; }
private:
    std::string name_;
    Accept accept_;
    Create create_;
};
class DownloaderRegistry {
public:
    bool add(std::shared_ptr<Downloader> downloader);
    bool remove(const std::string& name);
    std::shared_ptr<DownloadJob> create_job(std::shared_ptr<IDownloadItem> item) const;
    std::vector<std::shared_ptr<Downloader>> all() const;
private:
    mutable std::mutex mutex_;
    std::vector<std::shared_ptr<Downloader>> downloaders_;
};

class DownloadManager final : public DownloadManagerMinimalControl {
public:
    using LoadItems = std::function<std::vector<std::shared_ptr<IDownloadItem>>() >;
    using SaveItem = std::function<void(const IDownloadItem&)>;
    using RemoveItem = std::function<void(int64_t)>;
    DownloadManager(DownloaderRegistry& registry, LoadItems load = {}, SaveItem save = {}, RemoveItem remove = {});
    bool boot();
    int64_t add_download(NewDownloadItemProps props);
    bool delete_download(int64_t id, bool remove_output = true, DownloadItemContext context = {});
    bool resume(int64_t id, DownloadItemContext context = {});
    bool pause(int64_t id, DownloadItemContext context = {});
    bool reset(int64_t id, DownloadItemContext context = {});
    bool update_download_item(int64_t id, const std::function<void(IDownloadItem&)>& updater,
        std::shared_ptr<DownloadJobExtraConfig> extra = {});
    std::vector<std::shared_ptr<IDownloadItem>> download_list() const;
    std::shared_ptr<DownloadJob> job(int64_t id) const;
    std::optional<DownloadJobStatus> job_status(int64_t id) const;
    std::filesystem::path calculate_output_file(const IDownloadItem& item) const;
    int32_t active_count() const;
    void start_job(int64_t id, DownloadItemContext context = {}) override;
    void stop_job(int64_t id, DownloadItemContext context = {}) override;
    bool can_activate_job(int64_t id) const override;
    uint64_t subscribe(Listener listener) override;
    void unsubscribe(uint64_t token) override;
private:
    void emit(DownloadManagerEventType type, const std::shared_ptr<IDownloadItem>& item,
        const DownloadItemContext& context, std::string error = {});
    std::shared_ptr<DownloadJob> create_job_locked(const std::shared_ptr<IDownloadItem>& item);
    DownloaderRegistry& registry_;
    LoadItems load_;
    SaveItem save_;
    RemoveItem remove_;
    mutable std::mutex mutex_;
    std::map<int64_t, std::shared_ptr<IDownloadItem>> items_;
    std::map<int64_t, std::shared_ptr<DownloadJob>> jobs_;
    std::map<int64_t, DownloadItemContext> contexts_;
    std::map<uint64_t, Listener> listeners_;
    int64_t next_id_ = 0;
    uint64_t next_listener_ = 1;
    bool booted_ = false;
};

} // namespace ndm

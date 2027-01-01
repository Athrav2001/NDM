#pragma once

#include "ndm_manager.hpp"
#include "ndm_parts.hpp"

#include <condition_variable>
#include <map>
#include <thread>

namespace ndm {

struct IDownloadItemState {
    virtual ~IDownloadItemState() = default;
    int64_t id = -1;
    std::string folder, name, download_link, save_location;
    int64_t content_length = -1, date_added = 0, start_time = -1, complete_time = -1;
    std::string full_path() const { return (std::filesystem::path(folder) / name).string(); }
    virtual bool is_finished() const noexcept = 0;
};
struct CompletedDownloadItemState final : IDownloadItemState {
    bool is_finished() const noexcept override { return true; }
    static CompletedDownloadItemState from_item(const IDownloadItem& item);
};
struct UiPart {
    int64_t id = 0;
    PartStatus status = PartStatus::Idle;
    int64_t how_much_proceeded = 0;
    std::optional<int32_t> percent;
    std::optional<int64_t> length;
    float part_space = 0;
    static UiPart from_range(const RangedPart& part, int64_t total_length);
    static UiPart from_segment(const MediaSegment& part, size_t total_parts);
};
struct ProcessingDownloadItemState final : IDownloadItemState {
    DownloadJobStatus status;
    int64_t speed = 0, progress = 0;
    bool support_resume = false, is_waiting = false;
    std::vector<UiPart> parts;
    std::optional<int32_t> percent;
    std::optional<int64_t> remaining_seconds;
    bool is_finished() const noexcept override { return false; }
    bool got_any_progress() const noexcept { return progress > 0; }
    bool can_be_paused() const noexcept { return is_waiting || (status.active() && status.phase != DownloadJobPhase::PreparingFile); }
    bool can_be_resumed() const noexcept { return status.resumable() && !is_waiting; }
};
struct ProcessingDownloadItemFactoryInputs {
    std::shared_ptr<DownloadJob> job;
    int64_t speed = 0;
    bool is_waiting = false;
};
class DownloadItemStateFactory {
public:
    virtual ~DownloadItemStateFactory() = default;
    virtual ProcessingDownloadItemState create_processing(const ProcessingDownloadItemFactoryInputs& input) const;
    virtual CompletedDownloadItemState create_completed(const IDownloadItem& item) const;
};

class IDownloadMonitor {
public:
    virtual ~IDownloadMonitor() = default;
    virtual void set_use_average_speed(bool enabled) = 0;
    virtual bool use_average_speed() const = 0;
    virtual std::vector<ProcessingDownloadItemState> active_downloads() const = 0;
    virtual std::vector<CompletedDownloadItemState> completed_downloads() const = 0;
    virtual std::vector<std::shared_ptr<IDownloadItemState>> download_list() const = 0;
    virtual int32_t active_count() const = 0;
    virtual void wait_for_download_to_finish_or_cancel(int64_t id) = 0;
};

class DownloadMonitor final : public IDownloadMonitor {
public:
    using IsWaiting = std::function<bool(int64_t)>;
    DownloadMonitor(DownloadManager& manager, std::shared_ptr<const DownloadItemStateFactory> factory,
        IsWaiting is_waiting = {});
    ~DownloadMonitor() override;
    void set_use_average_speed(bool enabled) override;
    bool use_average_speed() const override;
    std::vector<ProcessingDownloadItemState> active_downloads() const override;
    std::vector<CompletedDownloadItemState> completed_downloads() const override;
    std::vector<std::shared_ptr<IDownloadItemState>> download_list() const override;
    int32_t active_count() const override;
    void wait_for_download_to_finish_or_cancel(int64_t id) override;
private:
    void refresh();
    void on_event(const DownloadManagerEvent& event);
    void sample_speed();
    DownloadManager& manager_;
    std::shared_ptr<const DownloadItemStateFactory> factory_;
    IsWaiting is_waiting_;
    mutable std::mutex mutex_;
    std::condition_variable cv_;
    std::vector<ProcessingDownloadItemState> active_;
    std::vector<CompletedDownloadItemState> completed_;
    std::map<int64_t, int64_t> previous_bytes_;
    std::map<int64_t, int64_t> speeds_;
    std::map<int64_t, std::vector<int64_t>> speed_history_;
    std::map<int64_t, bool> terminal_;
    bool average_ = false;
    bool sampling_active_ = false;
    bool stopping_ = false;
    uint64_t listener_token_ = 0;
    std::thread sampler_;
};

} // namespace ndm

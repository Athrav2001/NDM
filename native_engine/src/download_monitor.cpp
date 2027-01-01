#include "ndm_monitor.hpp"

#include <algorithm>
#include <chrono>
#include <numeric>

namespace ndm {
namespace {
void copy_item_state(IDownloadItemState& state, const IDownloadItem& item) {
    state.id = item.id;
    state.folder = item.folder;
    state.name = item.name;
    state.download_link = item.link();
    state.content_length = item.content_length;
    state.save_location = item.name;
    state.date_added = item.date_added;
    state.start_time = item.start_time.value_or(-1);
    state.complete_time = item.complete_time.value_or(-1);
}
}

CompletedDownloadItemState CompletedDownloadItemState::from_item(const IDownloadItem& item) {
    CompletedDownloadItemState result;
    copy_item_state(result, item);
    return result;
}
UiPart UiPart::from_range(const RangedPart& part, int64_t total_length) {
    UiPart result;
    result.id = part.id();
    result.status = part.status;
    result.how_much_proceeded = part.how_much_proceeded();
    result.percent = part.percent() < 0 ? std::nullopt : std::optional<int32_t>(part.percent());
    result.length = part.bounded ? std::optional<int64_t>(part.to - part.from + 1) : std::nullopt;
    result.part_space = total_length <= 0 || !result.length || *result.length <= 0 ? 0.0F :
        static_cast<float>(static_cast<double>(*result.length) / static_cast<double>(total_length));
    return result;
}
UiPart UiPart::from_segment(const MediaSegment& part, size_t total_parts) {
    UiPart result;
    result.id = part.id();
    result.status = part.status;
    result.how_much_proceeded = part.how_much_proceeded();
    result.percent = part.percent() < 0 ? std::nullopt : std::optional<int32_t>(part.percent());
    result.length = part.length < 0 ? std::nullopt : std::optional<int64_t>(part.length);
    result.part_space = total_parts == 0 ? 0.0F : 1.0F / static_cast<float>(total_parts);
    return result;
}
ProcessingDownloadItemState DownloadItemStateFactory::create_processing(const ProcessingDownloadItemFactoryInputs& input) const {
    ProcessingDownloadItemState result;
    if (!input.job) return result;
    const auto item = input.job->item();
    copy_item_state(result, *item);
    result.status = input.job->status();
    result.speed = input.speed;
    result.is_waiting = input.is_waiting;
    result.progress = input.job->downloaded_size();
    if (item->content_length > 0) {
        result.percent = static_cast<int32_t>(std::clamp<long double>(
            (static_cast<long double>(result.progress) * 100.0L) / static_cast<long double>(item->content_length), 0.0L, 100.0L));
        if (input.speed > 0 && result.progress < item->content_length)
            result.remaining_seconds = (item->content_length - result.progress) / input.speed;
    }
    result.parts.push_back(UiPart{0, PartStatus::ReceivingData, result.progress, result.percent, item->content_length >= 0 ? std::optional<int64_t>(item->content_length) : std::nullopt, 1.0F});
    return result;
}
CompletedDownloadItemState DownloadItemStateFactory::create_completed(const IDownloadItem& item) const {
    return CompletedDownloadItemState::from_item(item);
}

DownloadMonitor::DownloadMonitor(DownloadManager& manager,
    std::shared_ptr<const DownloadItemStateFactory> factory, IsWaiting is_waiting)
    : manager_(manager), factory_(std::move(factory)), is_waiting_(std::move(is_waiting)) {
    if (!factory_) factory_ = std::make_shared<DownloadItemStateFactory>();
    listener_token_ = manager_.subscribe([this](const DownloadManagerEvent& event) { on_event(event); });
    refresh();
    sampler_ = std::thread([this] {
        std::unique_lock<std::mutex> lock(mutex_);
        for (;;) {
            cv_.wait(lock, [this] { return stopping_ || sampling_active_; });
            if (stopping_) break;
            if (cv_.wait_for(lock, std::chrono::seconds(1), [this] { return stopping_ || !sampling_active_; })) {
                if (stopping_) break;
                continue;
            }
            lock.unlock();
            sample_speed();
            lock.lock();
        }
    });
}
DownloadMonitor::~DownloadMonitor() {
    manager_.unsubscribe(listener_token_);
    { std::lock_guard<std::mutex> lock(mutex_); stopping_ = true; }
    cv_.notify_all();
    if (sampler_.joinable()) sampler_.join();
}
void DownloadMonitor::set_use_average_speed(bool enabled) { std::lock_guard<std::mutex> lock(mutex_); average_ = enabled; }
bool DownloadMonitor::use_average_speed() const { std::lock_guard<std::mutex> lock(mutex_); return average_; }
std::vector<ProcessingDownloadItemState> DownloadMonitor::active_downloads() const { std::lock_guard<std::mutex> lock(mutex_); return active_; }
std::vector<CompletedDownloadItemState> DownloadMonitor::completed_downloads() const { std::lock_guard<std::mutex> lock(mutex_); return completed_; }
std::vector<std::shared_ptr<IDownloadItemState>> DownloadMonitor::download_list() const {
    std::lock_guard<std::mutex> lock(mutex_);
    std::vector<std::shared_ptr<IDownloadItemState>> result;
    result.reserve(active_.size() + completed_.size());
    for (const auto& item : active_) result.push_back(std::make_shared<ProcessingDownloadItemState>(item));
    for (const auto& item : completed_) result.push_back(std::make_shared<CompletedDownloadItemState>(item));
    return result;
}
int32_t DownloadMonitor::active_count() const { std::lock_guard<std::mutex> lock(mutex_); return static_cast<int32_t>(std::count_if(active_.begin(), active_.end(), [](const auto& item) { return item.status.active(); })); }
void DownloadMonitor::wait_for_download_to_finish_or_cancel(int64_t id) {
    std::unique_lock<std::mutex> lock(mutex_);
    cv_.wait(lock, [this, id] { return stopping_ || terminal_.contains(id); });
    if (stopping_) throw std::runtime_error("download monitor stopped");
    if (!terminal_[id]) throw std::runtime_error("download canceled");
}
void DownloadMonitor::refresh() {
    const auto items = manager_.download_list();
    std::vector<ProcessingDownloadItemState> active;
    std::vector<CompletedDownloadItemState> completed;
    for (const auto& item : items) {
        if (item->status == DownloadStatus::Completed) {
            completed.push_back(factory_->create_completed(*item));
            continue;
        }
        const auto job = manager_.job(item->id);
        if (!job || job->status().phase == DownloadJobPhase::Finished) continue;
        int64_t speed = 0;
        bool average = false;
        std::vector<int64_t> history;
        { std::lock_guard<std::mutex> lock(mutex_); average = average_; speed = speeds_[item->id]; if (average) history = speed_history_[item->id]; }
        if (average && !history.empty()) speed = std::accumulate(history.begin(), history.end(), int64_t{0}) / static_cast<int64_t>(history.size());
        active.push_back(factory_->create_processing({job, speed, is_waiting_ ? is_waiting_(item->id) : false}));
    }
    {
        std::lock_guard<std::mutex> lock(mutex_);
        sampling_active_ = std::any_of(active.begin(), active.end(), [](const auto& item) { return item.status.active(); });
        active_ = std::move(active);
        completed_ = std::move(completed);
    }
    cv_.notify_all();
}
void DownloadMonitor::sample_speed() {
    const auto items = manager_.download_list();
    {
        std::lock_guard<std::mutex> lock(mutex_);
        for (const auto& item : items) {
            const auto job = manager_.job(item->id);
            if (!job) continue;
            const auto current = job->downloaded_size();
            const auto previous = previous_bytes_.find(item->id);
            const auto speed = previous == previous_bytes_.end() || current < previous->second ? 0 : current - previous->second;
            previous_bytes_[item->id] = current;
            speeds_[item->id] = speed;
            auto& history = speed_history_[item->id];
            history.push_back(speed);
            if (history.size() > 5) history.erase(history.begin());
        }
    }
    refresh();
    cv_.notify_all();
}
void DownloadMonitor::on_event(const DownloadManagerEvent& event) {
    if (event.type == DownloadManagerEventType::JobCompleted || event.type == DownloadManagerEventType::JobRemoved) {
        std::lock_guard<std::mutex> lock(mutex_);
        terminal_[event.item->id] = event.type == DownloadManagerEventType::JobCompleted;
        cv_.notify_all();
    } else if (event.type == DownloadManagerEventType::JobCanceled) {
        std::lock_guard<std::mutex> lock(mutex_);
        terminal_[event.item->id] = false;
        cv_.notify_all();
    }
    refresh();
}

} // namespace ndm

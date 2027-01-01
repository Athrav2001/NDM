#include "ndm_manager.hpp"

#include <algorithm>
#include <chrono>
#include <stdexcept>

namespace ndm {

CallbackDownloader::CallbackDownloader(std::string name, Accept accept, Create create)
    : name_(std::move(name)), accept_(std::move(accept)), create_(std::move(create)) {
    if (name_.empty() || !accept_ || !create_) throw std::invalid_argument("downloader needs name, accept, and create callbacks");
}
bool CallbackDownloader::accept(const IDownloadItem& item) const noexcept {
    try { return accept_(item); } catch (...) { return false; }
}
std::shared_ptr<DownloadJob> CallbackDownloader::create_job(std::shared_ptr<IDownloadItem> item) const {
    auto result = create_(std::move(item));
    if (!result) throw std::runtime_error("downloader returned an empty job");
    return result;
}
bool DownloaderRegistry::add(std::shared_ptr<Downloader> downloader) {
    if (!downloader) return false;
    std::lock_guard<std::mutex> lock(mutex_);
    if (std::any_of(downloaders_.begin(), downloaders_.end(), [&](const auto& item) { return item->name() == downloader->name(); })) return false;
    downloaders_.push_back(std::move(downloader));
    return true;
}
bool DownloaderRegistry::remove(const std::string& name) {
    std::lock_guard<std::mutex> lock(mutex_);
    const auto before = downloaders_.size();
    std::erase_if(downloaders_, [&](const auto& item) { return item->name() == name; });
    return before != downloaders_.size();
}
std::shared_ptr<DownloadJob> DownloaderRegistry::create_job(std::shared_ptr<IDownloadItem> item) const {
    if (!item) throw std::invalid_argument("download item is null");
    std::vector<std::shared_ptr<Downloader>> choices;
    { std::lock_guard<std::mutex> lock(mutex_); choices = downloaders_; }
    for (const auto& downloader : choices) {
        if (downloader->accept(*item)) return downloader->create_job(item);
    }
    throw std::runtime_error("download item type is not supported");
}
std::vector<std::shared_ptr<Downloader>> DownloaderRegistry::all() const { std::lock_guard<std::mutex> lock(mutex_); return downloaders_; }

DownloadManager::DownloadManager(DownloaderRegistry& registry, LoadItems load, SaveItem save, RemoveItem remove)
    : registry_(registry), load_(std::move(load)), save_(std::move(save)), remove_(std::move(remove)) {}
bool DownloadManager::boot() {
    std::vector<std::shared_ptr<IDownloadItem>> persisted = load_ ? load_() : std::vector<std::shared_ptr<IDownloadItem>>{};
    std::vector<std::shared_ptr<DownloadJob>> to_boot;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (booted_) return false;
        for (auto& item : persisted) {
            if (!item) continue;
            next_id_ = std::max(next_id_, item->id + 1);
            items_[item->id] = item;
            if (item->status != DownloadStatus::Completed) to_boot.push_back(create_job_locked(item));
        }
        booted_ = true;
    }
    for (const auto& job : to_boot) job->boot();
    return true;
}
std::shared_ptr<DownloadJob> DownloadManager::create_job_locked(const std::shared_ptr<IDownloadItem>& item) {
    const auto it = jobs_.find(item->id);
    if (it != jobs_.end()) return it->second;
    auto created = registry_.create_job(item);
    jobs_[item->id] = created;
    return created;
}
int64_t DownloadManager::add_download(NewDownloadItemProps props) {
    if (!props.item) throw std::invalid_argument("download item is null");
    props.item->validate_item();
    std::vector<int64_t> duplicate_ids;
    int64_t id = -1;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (!booted_) throw std::logic_error("download manager is not booted");
        const auto target = calculate_output_file(*props.item).lexically_normal();
        for (const auto& [existing_id, existing] : items_) {
            if (calculate_output_file(*existing).lexically_normal() == target) duplicate_ids.push_back(existing_id);
        }
        if (!duplicate_ids.empty() && props.duplicate_strategy == OnDuplicateStrategy::Abort)
            throw std::runtime_error("download destination already exists in the list");
        if (!duplicate_ids.empty() && props.duplicate_strategy == OnDuplicateStrategy::OverrideDownload) {
            for (const auto old_id : duplicate_ids) {
                const auto job_it = jobs_.find(old_id);
                if (job_it != jobs_.end()) { job_it->second->close(); jobs_.erase(job_it); }
                items_.erase(old_id);
                contexts_.erase(old_id);
            }
        }
        id = next_id_++;
        props.item->id = id;
        props.item->date_added = props.item->date_added == 0 ? static_cast<int64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count()) : props.item->date_added;
        props.item->start_time.reset();
        props.item->complete_time.reset();
        props.item->status = DownloadStatus::Added;
        if (props.duplicate_strategy == OnDuplicateStrategy::AddNumbered && !duplicate_ids.empty()) {
            const auto source = calculate_output_file(*props.item);
            const auto stem = source.stem().string();
            const auto extension = source.extension().string();
            for (int32_t suffix = 1; suffix < 100000; ++suffix) {
                auto candidate = source.parent_path() / (stem + " (" + std::to_string(suffix) + ")" + extension);
                const bool in_use = std::any_of(items_.begin(), items_.end(), [&](const auto& entry) {
                    return calculate_output_file(*entry.second).lexically_normal() == candidate.lexically_normal();
                });
                if (!in_use) { props.item->name = candidate.filename().string(); break; }
            }
        }
        items_[id] = props.item;
        contexts_[id] = props.context;
        if (save_) save_(*props.item);
        auto created = create_job_locked(props.item);
        created->boot();
        if (props.extra_config) created->extra_configs_received(*props.extra_config);
    }
    for (const auto old_id : duplicate_ids) if (remove_) remove_(old_id);
    emit(DownloadManagerEventType::JobAdded, props.item, props.context);
    return id;
}
bool DownloadManager::delete_download(int64_t id, bool remove_output, DownloadItemContext context) {
    std::shared_ptr<IDownloadItem> item;
    std::shared_ptr<DownloadJob> target;
    DownloadItemContext event_context;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        const auto found = items_.find(id);
        if (found == items_.end()) return false;
        item = found->second;
        target = jobs_.contains(id) ? jobs_.at(id) : create_job_locked(item);
        target->boot();
        event_context = contexts_[id].plus(context);
        jobs_.erase(id);
        items_.erase(id);
        contexts_.erase(id);
    }
    target->download_removed(remove_output || item->status != DownloadStatus::Completed);
    target->close();
    if (remove_) remove_(id);
    emit(DownloadManagerEventType::JobRemoved, item, event_context);
    return true;
}
bool DownloadManager::resume(int64_t id, DownloadItemContext context) {
    std::shared_ptr<DownloadJob> target;
    std::shared_ptr<IDownloadItem> item;
    DownloadItemContext merged;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        const auto found = items_.find(id);
        if (found == items_.end()) return false;
        item = found->second;
        if (item->status == DownloadStatus::Completed) return false;
        target = create_job_locked(item);
        merged = contexts_[id].plus(context);
        contexts_[id] = merged;
        item->status = DownloadStatus::Downloading;
        if (!item->start_time) {
            item->start_time = static_cast<int64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(
                std::chrono::system_clock::now().time_since_epoch()).count());
        }
    }
    emit(DownloadManagerEventType::JobStarting, item, merged);
    emit(DownloadManagerEventType::JobResumed, item, merged);
    emit(DownloadManagerEventType::JobStarted, item, merged);
    try {
        target->boot();
        target->resume();
        if (save_) save_(*item);
        if (target->status().phase == DownloadJobPhase::Finished)
            emit(DownloadManagerEventType::JobCompleted, item, merged);
        else if (target->status().download_status == DownloadStatus::Error)
            emit(DownloadManagerEventType::JobFailed, item, merged, target->status().error);
        return true;
    } catch (const std::exception& error) {
        emit(DownloadManagerEventType::JobFailed, item, merged, error.what());
        return false;
    }
}
bool DownloadManager::pause(int64_t id, DownloadItemContext context) {
    std::shared_ptr<DownloadJob> target;
    std::shared_ptr<IDownloadItem> item;
    DownloadItemContext merged;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        const auto found = jobs_.find(id);
        if (found == jobs_.end()) return false;
        target = found->second;
        item = items_.at(id);
        merged = contexts_[id].plus(context);
        contexts_[id] = merged;
    }
    target->pause();
    if (save_) save_(*item);
    emit(DownloadManagerEventType::JobPaused, item, merged, target->status().error);
    return true;
}
bool DownloadManager::reset(int64_t id, DownloadItemContext context) {
    std::shared_ptr<DownloadJob> target;
    { std::lock_guard<std::mutex> lock(mutex_); const auto it = items_.find(id); if (it == items_.end()) return false; contexts_[id] = contexts_[id].plus(context); target = create_job_locked(it->second); }
    target->boot();
    target->reset();
    if (save_) save_(*target->item());
    return true;
}
bool DownloadManager::update_download_item(int64_t id, const std::function<void(IDownloadItem&)>& updater,
    std::shared_ptr<DownloadJobExtraConfig> extra) {
    std::shared_ptr<DownloadJob> target;
    { std::lock_guard<std::mutex> lock(mutex_); const auto it = items_.find(id); if (it == items_.end()) return false; target = create_job_locked(it->second); }
    target->boot();
    auto item = target->change_config(updater, std::move(extra));
    { std::lock_guard<std::mutex> lock(mutex_); items_[id] = item; }
    if (save_) save_(*item);
    emit(DownloadManagerEventType::JobChanged, item, contexts_[id]);
    return true;
}
std::vector<std::shared_ptr<IDownloadItem>> DownloadManager::download_list() const {
    std::lock_guard<std::mutex> lock(mutex_);
    std::vector<std::shared_ptr<IDownloadItem>> result;
    for (const auto& [id, item] : items_) { (void)id; result.push_back(item); }
    return result;
}
std::shared_ptr<DownloadJob> DownloadManager::job(int64_t id) const { std::lock_guard<std::mutex> lock(mutex_); const auto it = jobs_.find(id); return it == jobs_.end() ? nullptr : it->second; }
std::optional<DownloadJobStatus> DownloadManager::job_status(int64_t id) const { const auto target = job(id); return target ? std::optional<DownloadJobStatus>(target->status()) : std::nullopt; }
std::filesystem::path DownloadManager::calculate_output_file(const IDownloadItem& item) const {
    std::string clean;
    for (const char c : item.name) clean.push_back(c == '/' || c == '\\' || c == ':' || c == '*' || c == '?' || c == '"' || c == '<' || c == '>' || c == '|' || c == '\0' ? '_' : c);
    if (clean.empty()) clean = "download.bin";
    return std::filesystem::path(item.folder) / clean;
}
int32_t DownloadManager::active_count() const { std::lock_guard<std::mutex> lock(mutex_); return static_cast<int32_t>(std::count_if(jobs_.begin(), jobs_.end(), [](const auto& entry) { return entry.second->status().active(); })); }
void DownloadManager::start_job(int64_t id, DownloadItemContext context) { (void)resume(id, std::move(context)); }
void DownloadManager::stop_job(int64_t id, DownloadItemContext context) { (void)pause(id, std::move(context)); }
bool DownloadManager::can_activate_job(int64_t id) const { const auto value = job_status(id); return value && value->resumable(); }
uint64_t DownloadManager::subscribe(Listener listener) { if (!listener) return 0; std::lock_guard<std::mutex> lock(mutex_); const auto token = next_listener_++; listeners_[token] = std::move(listener); return token; }
void DownloadManager::unsubscribe(uint64_t token) { std::lock_guard<std::mutex> lock(mutex_); listeners_.erase(token); }
void DownloadManager::emit(DownloadManagerEventType type, const std::shared_ptr<IDownloadItem>& item,
    const DownloadItemContext& context, std::string error) {
    std::vector<Listener> listeners;
    { std::lock_guard<std::mutex> lock(mutex_); for (const auto& [token, listener] : listeners_) { (void)token; listeners.push_back(listener); } }
    const DownloadManagerEvent event{type, item, context, std::move(error)};
    for (const auto& listener : listeners) listener(event);
}

} // namespace ndm

#pragma once

#include "ndm_categories.hpp"
#include "ndm_manager.hpp"
#include "ndm_queue.hpp"

#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace ndm {

class IPerHostSettingsStorage {
public:
    virtual ~IPerHostSettingsStorage() = default;
    virtual std::vector<PerHostSettingsItem> get() const = 0;
    virtual void set(std::vector<PerHostSettingsItem> settings) = 0;
};
class InMemoryPerHostSettingsStorage final : public IPerHostSettingsStorage {
public:
    std::vector<PerHostSettingsItem> get() const override;
    void set(std::vector<PerHostSettingsItem> settings) override;
private:
    mutable std::mutex mutex_;
    std::vector<PerHostSettingsItem> settings_;
};
class PerHostSettingsManager {
public:
    explicit PerHostSettingsManager(std::shared_ptr<IPerHostSettingsStorage> storage);
    std::vector<PerHostSettingsItem> storage_data() const;
    std::optional<PerHostSettingsItem> settings_for_host(const std::string& host) const;
    std::optional<PerHostSettingsItem> settings_for_url(const std::string& url) const;
    void set_settings_data(std::vector<PerHostSettingsItem> values);
private:
    std::shared_ptr<IPerHostSettingsStorage> storage_;
};

class OnDownloadCompletionAction {
public:
    virtual ~OnDownloadCompletionAction() = default;
    virtual void on_download_completed(const IDownloadItem& item) = 0;
};
class OnDownloadCompletionActionProvider {
public:
    virtual ~OnDownloadCompletionActionProvider() = default;
    virtual std::vector<std::shared_ptr<OnDownloadCompletionAction>> actions_for(const IDownloadItem& item) = 0;
};
class NoOpOnDownloadCompletionActionProvider final : public OnDownloadCompletionActionProvider {
public:
    std::vector<std::shared_ptr<OnDownloadCompletionAction>> actions_for(const IDownloadItem&) override { return {}; }
};
class CBridgeOnDownloadCompletionActionProvider final : public OnDownloadCompletionActionProvider {
public:
    std::vector<std::shared_ptr<OnDownloadCompletionAction>> actions_for(const IDownloadItem&) override;
};
class CallbackOnDownloadCompletionAction final : public OnDownloadCompletionAction {
public:
    using Callback = std::function<void(const IDownloadItem&)>;
    explicit CallbackOnDownloadCompletionAction(Callback callback) : callback_(std::move(callback)) {}
    void on_download_completed(const IDownloadItem& item) override { if (callback_) callback_(item); }
private:
    Callback callback_;
};
class OnDownloadCompletionActionRunner {
public:
    OnDownloadCompletionActionRunner(DownloadManagerMinimalControl& manager,
        OnDownloadCompletionActionProvider& provider) : manager_(manager), provider_(provider) {}
    ~OnDownloadCompletionActionRunner() { stop_listening(); }
    void start_listening();
    void stop_listening();
private:
    DownloadManagerMinimalControl& manager_;
    OnDownloadCompletionActionProvider& provider_;
    std::mutex mutex_;
    uint64_t token_ = 0;
};

class OnQueueEventAction {
public:
    virtual ~OnQueueEventAction() = default;
    virtual void on_queue_completed(int64_t queue_id) = 0;
    virtual void on_queue_end_time_reached(int64_t queue_id) = 0;
};
class OnQueueCompletionActionProvider {
public:
    virtual ~OnQueueCompletionActionProvider() = default;
    virtual std::vector<std::shared_ptr<OnQueueEventAction>> actions_for(int64_t queue_id) = 0;
};
class NoOpOnQueueCompletionActionProvider final : public OnQueueCompletionActionProvider {
public:
    std::vector<std::shared_ptr<OnQueueEventAction>> actions_for(int64_t) override { return {}; }
};
class CBridgeOnQueueCompletionActionProvider final : public OnQueueCompletionActionProvider {
public:
    std::vector<std::shared_ptr<OnQueueEventAction>> actions_for(int64_t) override;
};
class CallbackOnQueueEventAction final : public OnQueueEventAction {
public:
    using Callback = std::function<void(int64_t)>;
    CallbackOnQueueEventAction(Callback completed, Callback ended) : completed_(std::move(completed)), ended_(std::move(ended)) {}
    void on_queue_completed(int64_t id) override { if (completed_) completed_(id); }
    void on_queue_end_time_reached(int64_t id) override { if (ended_) ended_(id); }
private:
    Callback completed_, ended_;
};
class OnQueueEventActionRunner {
public:
    OnQueueEventActionRunner(QueueManager& manager, OnQueueCompletionActionProvider& provider)
        : manager_(manager), provider_(provider) {}
    ~OnQueueEventActionRunner() { stop_listening(); }
    void start_listening();
    void stop_listening();
private:
    QueueManager& manager_;
    OnQueueCompletionActionProvider& provider_;
    std::mutex mutex_;
    uint64_t token_ = 0;
};

} // namespace ndm

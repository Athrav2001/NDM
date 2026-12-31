#include "ndm_completion.hpp"

#include <algorithm>
#include <cctype>

namespace ndm {
namespace {
std::string lower(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}
std::optional<std::string> host_from_url(const std::string& url) {
    const auto scheme = url.find("://");
    if (scheme == std::string::npos) return std::nullopt;
    const auto start = scheme + 3;
    const auto end = url.find_first_of("/?#", start);
    auto authority = url.substr(start, end == std::string::npos ? end : end - start);
    const auto at = authority.rfind('@');
    if (at != std::string::npos) authority.erase(0, at + 1);
    if (authority.empty()) return std::nullopt;
    if (authority.front() == '[') {
        const auto close = authority.find(']');
        if (close == std::string::npos) return std::nullopt;
        return lower(authority.substr(1, close - 1));
    }
    const auto colon = authority.rfind(':');
    if (colon != std::string::npos) authority.resize(colon);
    return authority.empty() ? std::nullopt : std::optional<std::string>(lower(authority));
}
size_t wildcard_count(const std::string& pattern) { return static_cast<size_t>(std::count(pattern.begin(), pattern.end(), '*')); }
}

std::vector<std::shared_ptr<OnDownloadCompletionAction>> CBridgeOnDownloadCompletionActionProvider::actions_for(const IDownloadItem&) {
    return {std::make_shared<CallbackOnDownloadCompletionAction>([](const IDownloadItem& item) {
        ndm_dispatch_completion_event(1, item.id);
    })};
}
std::vector<std::shared_ptr<OnQueueEventAction>> CBridgeOnQueueCompletionActionProvider::actions_for(int64_t) {
    return {std::make_shared<CallbackOnQueueEventAction>(
        [](int64_t id) { ndm_dispatch_completion_event(2, id); },
        [](int64_t id) { ndm_dispatch_completion_event(3, id); })};
}

std::vector<PerHostSettingsItem> InMemoryPerHostSettingsStorage::get() const { std::lock_guard<std::mutex> lock(mutex_); return settings_; }
void InMemoryPerHostSettingsStorage::set(std::vector<PerHostSettingsItem> settings) { std::lock_guard<std::mutex> lock(mutex_); settings_ = std::move(settings); }
PerHostSettingsManager::PerHostSettingsManager(std::shared_ptr<IPerHostSettingsStorage> storage) : storage_(std::move(storage)) {
    if (!storage_) throw std::invalid_argument("per-host settings manager requires storage");
}
std::vector<PerHostSettingsItem> PerHostSettingsManager::storage_data() const { return storage_->get(); }
std::optional<PerHostSettingsItem> PerHostSettingsManager::settings_for_host(const std::string& host) const {
    auto values = storage_->get();
    std::stable_sort(values.begin(), values.end(), [](const auto& a, const auto& b) { return wildcard_count(a.host) < wildcard_count(b.host); });
    for (const auto& value : values) if (ndm_wildcard_match(host.c_str(), value.host.c_str()) == 1) return value;
    return std::nullopt;
}
std::optional<PerHostSettingsItem> PerHostSettingsManager::settings_for_url(const std::string& url) const {
    const auto host = host_from_url(url);
    return host ? settings_for_host(*host) : std::nullopt;
}
void PerHostSettingsManager::set_settings_data(std::vector<PerHostSettingsItem> values) {
    std::vector<PerHostSettingsItem> filtered;
    for (auto& item : values) {
        if (item.host.empty()) continue;
        const auto duplicate = std::find_if(filtered.begin(), filtered.end(), [&](const auto& existing) { return existing.host == item.host; });
        if (duplicate == filtered.end()) filtered.push_back(std::move(item));
    }
    storage_->set(std::move(filtered));
}

void OnDownloadCompletionActionRunner::start_listening() {
    std::lock_guard<std::mutex> lock(mutex_);
    if (token_) manager_.unsubscribe(token_);
    token_ = manager_.subscribe([this](const DownloadManagerEvent& event) {
        if (event.type != DownloadManagerEventType::JobCompleted || !event.item) return;
        try {
            for (const auto& action : provider_.actions_for(*event.item)) {
                if (!action) continue;
                try { action->on_download_completed(*event.item); } catch (...) { }
            }
        } catch (...) { }
    });
}
void OnDownloadCompletionActionRunner::stop_listening() {
    std::lock_guard<std::mutex> lock(mutex_);
    if (token_) manager_.unsubscribe(token_);
    token_ = 0;
}
void OnQueueEventActionRunner::start_listening() {
    std::lock_guard<std::mutex> lock(mutex_);
    if (token_) manager_.unsubscribe(token_);
    token_ = manager_.subscribe([this](const QueueEvent& event) {
        if (event.type == QueueEventType::StartTimeReached) return;
        try {
            for (const auto& action : provider_.actions_for(event.queue_id)) {
                if (!action) continue;
                try {
                    if (event.type == QueueEventType::BecameEmpty) action->on_queue_completed(event.queue_id);
                    else if (event.type == QueueEventType::EndTimeReached && event.was_active) action->on_queue_end_time_reached(event.queue_id);
                } catch (...) { }
            }
        } catch (...) { }
    });
}
void OnQueueEventActionRunner::stop_listening() {
    std::lock_guard<std::mutex> lock(mutex_);
    if (token_) manager_.unsubscribe(token_);
    token_ = 0;
}

} // namespace ndm

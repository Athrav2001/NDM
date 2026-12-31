#pragma once

#include "ndm_destination.hpp"

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <stdexcept>
#include <string>
#include <typeindex>
#include <type_traits>
#include <utility>
#include <vector>

namespace ndm {

enum class DownloadStatus : int32_t { Error, Added, Paused, Downloading, Completed };
enum class DownloadJobPhase : int32_t { Downloading, Retrying, Resuming, PreparingFile, Canceled, Idle, Finished };
struct DownloadJobStatus {
    DownloadJobPhase phase = DownloadJobPhase::Idle;
    int32_t order = 2;
    DownloadStatus download_status = DownloadStatus::Added;
    int64_t retry_at_ms = 0;
    std::optional<int32_t> prepare_percent;
    std::string label;
    std::string error;
    bool active() const noexcept { return phase == DownloadJobPhase::Downloading || phase == DownloadJobPhase::Retrying || phase == DownloadJobPhase::Resuming || phase == DownloadJobPhase::PreparingFile; }
    bool resumable() const noexcept { return phase == DownloadJobPhase::Canceled || phase == DownloadJobPhase::Idle; }
};

class IDownloadCredentials {
public:
    virtual ~IDownloadCredentials() = default;
    virtual const std::string& link() const noexcept = 0;
    virtual const std::optional<std::string>& download_page() const noexcept = 0;
    virtual void validate_credentials() const = 0;
};

struct IDownloadItem : virtual IDownloadCredentials {
    static constexpr int64_t length_unknown = -1;
    int64_t id = 0;
    std::string folder, name, url;
    int64_t content_length = length_unknown;
    std::optional<std::string> page;
    int64_t date_added = 0;
    std::optional<int64_t> start_time, complete_time;
    DownloadStatus status = DownloadStatus::Added;
    std::optional<int32_t> preferred_connection_count;
    int64_t speed_limit = 0;
    std::optional<std::string> file_checksum;
    const std::string& link() const noexcept override { return url; }
    const std::optional<std::string>& download_page() const noexcept override { return page; }
    void validate_credentials() const override { if (url.empty()) throw std::invalid_argument("download link is empty"); }
    virtual void validate_item() const {
        validate_credentials();
        if (id < 0 || content_length < length_unknown || speed_limit < 0 || (preferred_connection_count && *preferred_connection_count <= 0))
            throw std::invalid_argument("download item fields are invalid");
    }
};

class DownloadJobExtraConfig { public: virtual ~DownloadJobExtraConfig() = default; };

class DownloadItemContext {
public:
    struct Element {
        virtual ~Element() = default;
        virtual std::type_index key() const noexcept = 0;
    };
    DownloadItemContext() = default;
    template<class T> std::shared_ptr<const T> get() const {
        static_assert(std::is_base_of_v<Element, T>);
        const auto it = std::find_if(elements_.rbegin(), elements_.rend(), [](const auto& e) { return e->key() == typeid(T); });
        return it == elements_.rend() ? nullptr : std::dynamic_pointer_cast<const T>(*it);
    }
    template<class T> bool contains() const { return static_cast<bool>(get<T>()); }
    DownloadItemContext plus(const DownloadItemContext& other) const {
        DownloadItemContext result = *this;
        for (const auto& element : other.elements_) {
            std::erase_if(result.elements_, [&element](const auto& current) { return current->key() == element->key(); });
            result.elements_.push_back(element);
        }
        return result;
    }
    bool empty() const noexcept { return elements_.empty(); }
    size_t size() const noexcept { return elements_.size(); }
    template<class T> void set(std::shared_ptr<const T> element) {
        static_assert(std::is_base_of_v<Element, T>);
        if (!element) throw std::invalid_argument("context element is null");
        std::erase_if(elements_, [&element](const auto& item) { return item->key() == element->key(); });
        elements_.push_back(std::move(element));
    }
    template<class T> void minus() { std::erase_if(elements_, [](const auto& e) { return e->key() == typeid(T); }); }
    const std::vector<std::shared_ptr<const Element>>& elements() const noexcept { return elements_; }
private:
    std::vector<std::shared_ptr<const Element>> elements_;
};

struct CanPerformRemove { virtual ~CanPerformRemove() = default; };
struct CanPerformResume { virtual ~CanPerformResume() = default; };
struct CanPerformPause { virtual ~CanPerformPause() = default; };
struct User final : CanPerformPause, CanPerformResume, CanPerformRemove {};
struct DuplicateRemoval final : CanPerformRemove {};
struct QueueActor final : CanPerformPause, CanPerformResume, CanPerformRemove { explicit QueueActor(int64_t value) : queue_id(value) {} int64_t queue_id; };
struct StoppedBy final : DownloadItemContext::Element { explicit StoppedBy(std::shared_ptr<const CanPerformPause> v) : by(std::move(v)) {} std::shared_ptr<const CanPerformPause> by; std::type_index key() const noexcept override { return typeid(StoppedBy); } };
struct ResumedBy final : DownloadItemContext::Element { explicit ResumedBy(std::shared_ptr<const CanPerformResume> v) : by(std::move(v)) {} std::shared_ptr<const CanPerformResume> by; std::type_index key() const noexcept override { return typeid(ResumedBy); } };
struct RemovedBy final : DownloadItemContext::Element { explicit RemovedBy(std::shared_ptr<const CanPerformRemove> v) : by(std::move(v)) {} std::shared_ptr<const CanPerformRemove> by; std::type_index key() const noexcept override { return typeid(RemovedBy); } };

class DownloadJob {
public:
    explicit DownloadJob(std::shared_ptr<IDownloadItem> item) : item_(std::move(item)) { if (!item_) throw std::invalid_argument("download job requires an item"); }
    virtual ~DownloadJob() = default;
    DownloadJob(const DownloadJob&) = delete;
    DownloadJob& operator=(const DownloadJob&) = delete;
    int64_t id() const noexcept { return item_->id; }
    std::shared_ptr<IDownloadItem> item() const noexcept { return item_; }
    DownloadJobStatus status() const { std::lock_guard<std::mutex> lock(mutex_); return status_; }
    bool is_active() const { std::lock_guard<std::mutex> lock(mutex_); return active_; }
    void boot() { std::lock_guard<std::mutex> lock(mutex_); if (booted_) return; actual_boot(); booted_ = true; }
    virtual void actual_boot() = 0;
    virtual void initialize_destination() = 0;
    virtual void reset() = 0;
    virtual void resume() = 0;
    virtual void pause(std::string reason = "canceled") = 0;
    virtual void save_state() = 0;
    virtual std::shared_ptr<DownloadDestination> destination() = 0;
    virtual int64_t downloaded_size() const = 0;
    virtual void reload_settings() = 0;
    virtual std::shared_ptr<IDownloadItem> change_config(const std::function<void(IDownloadItem&)>& updater,
        std::shared_ptr<DownloadJobExtraConfig> extra = {}) = 0;
    virtual void extra_configs_received(const DownloadJobExtraConfig&) = 0;
    void download_removed(bool remove_output_file = true) {
        ensure_booted();
        auto target = destination();
        target->cleanup();
        if (remove_output_file) {
            std::error_code ec;
            std::filesystem::remove(target->output_path(), ec);
        }
    }
    virtual void close() { }
protected:
    void ensure_booted() const { if (!booted_) throw std::logic_error("DownloadJob is not booted"); }
    void set_status(DownloadJobStatus value) { std::lock_guard<std::mutex> lock(mutex_); status_ = std::move(value); active_ = status_.active(); }
    std::shared_ptr<IDownloadItem> item_;
    mutable std::mutex mutex_;
    DownloadJobStatus status_;
    bool booted_ = false, active_ = false;
};

} // namespace ndm

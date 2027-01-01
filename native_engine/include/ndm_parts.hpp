#pragma once

#include <algorithm>
#include <cstdint>
#include <memory>
#include <string>
#include <variant>
#include <vector>

namespace ndm {

enum class PartStatus : int32_t { Idle = 0, Canceled = 1, Completed = 2, Connecting = 3, ReceivingData = 4 };
enum class PartActivity : int32_t { Inactive = 0, Active = 1 };

struct DownloadPart {
    virtual ~DownloadPart() = default;
    int64_t current = 0;
    PartStatus status = PartStatus::Idle;
    virtual bool is_completed() const = 0;
    virtual int64_t how_much_proceeded() const = 0;
    virtual void reset_current() = 0;
    virtual int64_t id() const = 0;
    virtual int32_t percent() const = 0;
};

struct RangedPart final : DownloadPart {
    int64_t from = 0;
    bool bounded = false;
    int64_t to = 0;
    bool is_completed() const override { return bounded && current == to + 1; }
    int64_t how_much_proceeded() const override { return current - from; }
    void reset_current() override { current = from; }
    int64_t id() const override { return from; }
    int32_t percent() const override {
        if (!bounded || to < from) return -1;
        const auto length = to - from + 1;
        if (length == 0) return 0;
        return static_cast<int32_t>((static_cast<long double>(how_much_proceeded()) / length) * 100.0L);
    }
    int64_t remaining_length() const { return bounded ? to - current + 1 : -1; }
    int64_t part_length() const { return bounded ? to - from + 1 : -1; }
    void set_blind_as_completed() { bounded = true; to = current - 1; }
};

struct MediaSegment final : DownloadPart {
    int64_t segment_index = 0;
    std::string link;
    int64_t length = -1;
    double duration = 0;
    bool completed = false;
    bool is_completed() const override { return completed; }
    int64_t how_much_proceeded() const override { return current; }
    void reset_current() override { current = 0; }
    int64_t id() const override { return segment_index; }
    int32_t percent() const override {
        return length < 0 ? -1 : (length == 0 ? 0 : static_cast<int32_t>((static_cast<long double>(current) / length) * 100.0L));
    }
};

struct RangedParts { std::vector<RangedPart> list; };
struct MediaSegments { std::vector<MediaSegment> list; };
using Parts = std::variant<RangedParts, MediaSegments>;

} // namespace ndm

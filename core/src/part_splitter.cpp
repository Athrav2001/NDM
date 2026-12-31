#include "neo/part_splitter.hpp"

#include <algorithm>

namespace neo {

std::vector<PartState> create_initial_parts(int64_t content_length,
                                            int requested_threads,
                                            int64_t min_part_size_bytes) {
    std::vector<PartState> parts;
    if (content_length <= 0) {
        PartState p;
        p.id = 0;
        p.from = 0;
        p.to = -1;
        parts.push_back(p);
        return parts;
    }

    int threads = std::max(1, requested_threads);
    int64_t max_parts_by_size = std::max<int64_t>(1, content_length / std::max<int64_t>(1, min_part_size_bytes));
    int count = static_cast<int>(std::min<int64_t>(threads, max_parts_by_size));

    int64_t base_size = content_length / count;
    int64_t remainder = content_length % count;
    int64_t offset = 0;

    parts.reserve(static_cast<size_t>(count));
    for (int i = 0; i < count; ++i) {
        int64_t len = base_size + (i < remainder ? 1 : 0);
        PartState p;
        p.id = i;
        p.from = offset;
        p.to = offset + len - 1;
        parts.push_back(p);
        offset += len;
    }
    return parts;
}

std::optional<PartState> split_largest_part(std::vector<PartState>& parts,
                                            int64_t min_part_size_bytes) {
    int best_idx = -1;
    int64_t best_remaining = 0;
    int max_id = -1;

    for (size_t i = 0; i < parts.size(); ++i) {
        const auto& p = parts[i];
        max_id = std::max(max_id, p.id);
        if (p.finished || p.to < p.from) continue;
        int64_t rem = p.remaining();
        if (rem >= min_part_size_bytes * 2 && rem > best_remaining) {
            best_remaining = rem;
            best_idx = static_cast<int>(i);
        }
    }

    if (best_idx < 0) return std::nullopt;

    auto& donor = parts[static_cast<size_t>(best_idx)];
    int64_t half = best_remaining / 2;
    int64_t new_from = donor.to - half + 1;

    PartState child;
    child.id = max_id + 1;
    child.from = new_from;
    child.to = donor.to;
    child.current = 0;
    child.finished = false;
    child.status = "idle";

    donor.to = new_from - 1;
    parts.push_back(child);
    return child;
}

int64_t sum_downloaded_bytes(const std::vector<PartState>& parts) {
    int64_t sum = 0;
    for (const auto& p : parts) sum += p.current;
    return sum;
}

bool all_parts_finished(const std::vector<PartState>& parts) {
    if (parts.empty()) return false;
    for (const auto& p : parts) {
        if (!p.finished) return false;
    }
    return true;
}

} // namespace neo

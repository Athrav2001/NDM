#pragma once

#include "neo/types.hpp"
#include <cstdint>
#include <optional>
#include <vector>

namespace neo {

// Computes initial contiguous byte-range parts for a known content length.
std::vector<PartState> create_initial_parts(int64_t content_length,
                                            int requested_threads,
                                            int64_t min_part_size_bytes = 256 * 1024);

// Finds the part with the largest remaining byte count and splits it dynamically in half.
// Returns the newly created PartState (and updates the donor part's `to`), or std::nullopt
// if no part is large enough to split.
std::optional<PartState> split_largest_part(std::vector<PartState>& parts,
                                            int64_t min_part_size_bytes = 256 * 1024);

// Returns total downloaded bytes across all parts.
int64_t sum_downloaded_bytes(const std::vector<PartState>& parts);

// Returns true if every part is finished.
bool all_parts_finished(const std::vector<PartState>& parts);

} // namespace neo

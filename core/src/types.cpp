#include "neo/types.hpp"

#include <cctype>

namespace neo {

namespace {
std::string to_lower(std::string s) {
    for (char& c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return s;
}
} // namespace

std::string status_to_string(DownloadStatus status) {
    switch (status) {
        case DownloadStatus::Added: return "added";
        case DownloadStatus::Paused: return "paused";
        case DownloadStatus::Downloading: return "downloading";
        case DownloadStatus::Completed: return "completed";
        case DownloadStatus::Failed: return "failed";
        case DownloadStatus::Canceled: return "canceled";
    }
    return "added";
}

DownloadStatus status_from_string(const std::string& s) {
    std::string l = to_lower(s);
    if (l == "paused") return DownloadStatus::Paused;
    if (l == "downloading") return DownloadStatus::Downloading;
    if (l == "completed") return DownloadStatus::Completed;
    if (l == "failed") return DownloadStatus::Failed;
    if (l == "canceled" || l == "cancelled") return DownloadStatus::Canceled;
    return DownloadStatus::Added;
}

std::string kind_to_string(DownloadKind kind) {
    return kind == DownloadKind::Hls ? "hls" : "http";
}

DownloadKind kind_from_string(const std::string& s) {
    return to_lower(s) == "hls" ? DownloadKind::Hls : DownloadKind::Http;
}

} // namespace neo

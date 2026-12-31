#pragma once

#include <cstdint>
#include <stdexcept>
#include <string>
#include <utility>

namespace ndm {

class DownloadValidationException : public std::runtime_error {
public:
    DownloadValidationException(std::string message, bool critical, std::string cause = {})
        : std::runtime_error(std::move(message)), critical_(critical), cause_(std::move(cause)) {}
    [[nodiscard]] bool is_critical() const noexcept { return critical_; }
    [[nodiscard]] const std::string& cause_message() const noexcept { return cause_; }
private:
    bool critical_;
    std::string cause_;
};

class UnsuccessfulResponseException final : public std::runtime_error {
public:
    UnsuccessfulResponseException(int code, const std::string& message)
        : std::runtime_error(std::to_string(code) + " | " + message), code_(code) {}
    [[nodiscard]] int code() const noexcept { return code_; }
private:
    int code_;
};

class FileLengthChangedException final : public DownloadValidationException {
public:
    FileLengthChangedException(int64_t old_length, int64_t new_length)
        : DownloadValidationException("File size changed since last download! last time was " + std::to_string(old_length) + " now it's " + std::to_string(new_length), true),
          old_length_(old_length), new_length_(new_length) {}
    [[nodiscard]] int64_t old_length() const noexcept { return old_length_; }
    [[nodiscard]] int64_t new_length() const noexcept { return new_length_; }
private:
    int64_t old_length_, new_length_;
};

class ETagChangedException final : public DownloadValidationException {
public:
    ETagChangedException(std::string old_tag, std::string new_tag)
        : DownloadValidationException("File content changed since last download! last time was " + old_tag + " now it's " + new_tag, true),
          old_tag_(std::move(old_tag)), new_tag_(std::move(new_tag)) {}
private:
    std::string old_tag_, new_tag_;
};

class GotWebPageException final : public DownloadValidationException {
public:
    GotWebPageException() : DownloadValidationException("link is a webpage", true) {}
};

class NoSpaceInStorageException final : public DownloadValidationException {
public:
    NoSpaceInStorageException(int64_t available, int64_t required)
        : DownloadValidationException("No space available required=" + std::to_string(required) + " , available=" + std::to_string(available), true),
          available_(available), required_(required) {}
    [[nodiscard]] int64_t available() const noexcept { return available_; }
    [[nodiscard]] int64_t required() const noexcept { return required_; }
private:
    int64_t available_, required_;
};

class PartTooManyErrorException final : public std::runtime_error {
public:
    PartTooManyErrorException(std::string part, std::string cause)
        : std::runtime_error("this part " + part + " have too many errors"), cause_(std::move(cause)) {}
    [[nodiscard]] const std::string& cause_message() const noexcept { return cause_; }
private:
    std::string cause_;
};

class PrepareDestinationFailedException final : public DownloadValidationException {
public:
    explicit PrepareDestinationFailedException(std::string cause)
        : DownloadValidationException("Problem in preparing output: " + cause, true, std::move(cause)) {}
};

class ServerPartLengthMismatchException final : public DownloadValidationException {
public:
    ServerPartLengthMismatchException(int64_t start, int64_t end, int64_t expected, int64_t actual, bool has_end, bool has_expected, bool has_actual)
        : DownloadValidationException("Response Length not match.expecting '" + (has_expected ? std::to_string(expected) : "null") + "',but we got '" + (has_actual ? std::to_string(actual) : "null") + "',requested range is range is " + std::to_string(start) + "-" + (has_end ? std::to_string(end) : "null"), false) {}
};

class ServerResumeSupportChangeException final : public DownloadValidationException {
public:
    ServerResumeSupportChangeException() : DownloadValidationException("Server resume support changed, please restart the download manually", false) {}
};

class TooManyErrorException final : public std::runtime_error {
public:
    explicit TooManyErrorException(std::string cause) : std::runtime_error("Download is stopped because all parts exceeds max retries"), cause_(std::move(cause)) {}
    [[nodiscard]] const std::string& actual_cause() const noexcept { return cause_; }
private:
    std::string cause_;
};

} // namespace ndm

extern "C" {
enum NdmExceptionKind : int32_t {
    NDM_EXCEPTION_UNSUCCESSFUL_RESPONSE = 1,
    NDM_EXCEPTION_FILE_LENGTH_CHANGED = 2,
    NDM_EXCEPTION_ETAG_CHANGED = 3,
    NDM_EXCEPTION_GOT_WEB_PAGE = 4,
    NDM_EXCEPTION_NO_SPACE = 5,
    NDM_EXCEPTION_PART_TOO_MANY = 6,
    NDM_EXCEPTION_PREPARE_DESTINATION = 7,
    NDM_EXCEPTION_SERVER_PART_LENGTH = 8,
    NDM_EXCEPTION_SERVER_RESUME_CHANGED = 9,
    NDM_EXCEPTION_TOO_MANY = 10,
};
}

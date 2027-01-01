#include "ndm_exceptions.hpp"
#include "ndm_engine.h"

#include <cstring>
#include <string>

extern "C" {
NDM_API int32_t ndm_classify_exception(int32_t source_kind, int32_t http_code) {
    (void)http_code;
    switch (source_kind) {
        case 1: return 1; // CancellationException
        case 2: return 2; // InterruptedIOException
        case 3: return 3; // UnknownHostException, SocketException, SocketTimeoutException
        case 4: return 4; // UnSuccessfulResponseException
        default: return 0;
    }
}

NDM_API int32_t ndm_exception_describe(int32_t kind, int64_t first_number, int64_t second_number, int32_t http_code,
    const char* first_text, const char* second_text, char* message, size_t message_capacity, int32_t* critical) {
    if (!message || message_capacity == 0 || !critical) return -1;
    const std::string a = first_text ? first_text : "";
    const std::string b = second_text ? second_text : "";
    std::string result;
    *critical = 0;
    switch (kind) {
        case NDM_EXCEPTION_UNSUCCESSFUL_RESPONSE:
            result = std::to_string(http_code) + " | " + a;
            break;
        case NDM_EXCEPTION_FILE_LENGTH_CHANGED:
            result = "File size changed since last download! last time was " + std::to_string(first_number) + " now it's " + std::to_string(second_number);
            *critical = 1;
            break;
        case NDM_EXCEPTION_ETAG_CHANGED:
            result = "File content changed since last download! last time was " + a + " now it's " + b;
            *critical = 1;
            break;
        case NDM_EXCEPTION_GOT_WEB_PAGE:
            result = "link is a webpage";
            *critical = 1;
            break;
        case NDM_EXCEPTION_NO_SPACE:
            result = "No space available required=" + std::to_string(second_number) + " , available=" + std::to_string(first_number);
            *critical = 1;
            break;
        case NDM_EXCEPTION_PART_TOO_MANY:
            result = "this part " + a + " have too many errors";
            break;
        case NDM_EXCEPTION_PREPARE_DESTINATION:
            result = "Problem in preparing output: " + a;
            *critical = 1;
            break;
        case NDM_EXCEPTION_SERVER_PART_LENGTH:
            result = "Response Length not match.expecting '" + (first_number < 0 ? std::string("null") : std::to_string(first_number)) + "',but we got '" + (second_number < 0 ? std::string("null") : std::to_string(second_number)) + "',requested range is range is " + a + "-" + b;
            break;
        case NDM_EXCEPTION_SERVER_RESUME_CHANGED:
            result = "Server resume support changed, please restart the download manually";
            break;
        case NDM_EXCEPTION_TOO_MANY:
            result = "Download is stopped because all parts exceeds max retries";
            break;
        default: return -2;
    }
    if (result.size() + 1 > message_capacity) return -3;
    std::memcpy(message, result.c_str(), result.size() + 1);
    return 0;
}
} // extern "C"

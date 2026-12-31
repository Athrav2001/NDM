#pragma once

#include <array>
#include <cstdint>
#include <string>
#include <string_view>

namespace neo {

class Sha256 {
public:
    Sha256();

    void update(const uint8_t* data, size_t len);
    void update(std::string_view text);
    std::array<uint8_t, 32> finalize();
    std::string finalize_hex();

    static std::string hash_bytes(const uint8_t* data, size_t len);
    static std::string hash_string(std::string_view text);
    static bool hash_file(const std::string& path, std::string& out_hex);
    static bool verify_file(const std::string& path, std::string_view expected_hex);

private:
    void transform(const uint8_t block[64]);

    std::array<uint32_t, 8> state_{};
    uint64_t bit_count_ = 0;
    std::array<uint8_t, 64> buffer_{};
    size_t buffer_len_ = 0;
    bool finalized_ = false;
};

} // namespace neo

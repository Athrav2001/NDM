#include "ndm_core.hpp"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <thread>
#include <vector>

namespace ndm::core {

namespace {

static const uint8_t kInvSbox[256] = {
    0x52, 0x09, 0x6a, 0xd5, 0x30, 0x36, 0xa5, 0x38, 0xbf, 0x40, 0xa3, 0x9e, 0x81, 0xf3, 0xd7, 0xfb,
    0x7c, 0xe3, 0x39, 0x82, 0x9b, 0x2f, 0xff, 0x87, 0x34, 0x8e, 0x43, 0x44, 0xc4, 0xde, 0xe9, 0xcb,
    0x54, 0x7b, 0x94, 0x32, 0xa6, 0xc2, 0x23, 0x3d, 0xee, 0x4c, 0x95, 0x0b, 0x42, 0xfa, 0xc3, 0x4e,
    0x08, 0x2e, 0xa1, 0x66, 0x28, 0xd9, 0x24, 0xb2, 0x76, 0x5b, 0xa2, 0x49, 0x6d, 0x8b, 0xd1, 0x25,
    0x72, 0xf8, 0xf6, 0x64, 0x86, 0x68, 0x98, 0x16, 0xd4, 0xa4, 0x5c, 0xcc, 0x5d, 0x65, 0xb6, 0x92,
    0x6c, 0x70, 0x48, 0x50, 0xfd, 0xed, 0xb9, 0xda, 0x5e, 0x15, 0x46, 0x57, 0xa7, 0x8d, 0x9d, 0x84,
    0x90, 0xd8, 0xab, 0x00, 0x8c, 0xbc, 0xd3, 0x0a, 0xf7, 0xe4, 0x58, 0x05, 0xb8, 0xb3, 0x45, 0x06,
    0xd0, 0x2c, 0x1e, 0x8f, 0xca, 0x3f, 0x0f, 0x02, 0xc1, 0xaf, 0xbd, 0x03, 0x01, 0x13, 0x8a, 0x6b,
    0x3a, 0x91, 0x11, 0x41, 0x4f, 0x67, 0xdc, 0xea, 0x97, 0xf2, 0xcf, 0xce, 0xf0, 0xb4, 0xe6, 0x73,
    0x96, 0xac, 0x74, 0x22, 0xe7, 0xad, 0x35, 0x85, 0xe2, 0xf9, 0x37, 0xe8, 0x1c, 0x75, 0xdf, 0x6e,
    0x47, 0xf1, 0x1a, 0x71, 0x1d, 0x29, 0xc5, 0x89, 0x6f, 0xb7, 0x62, 0x0e, 0xaa, 0x18, 0xbe, 0x1b,
    0xfc, 0x56, 0x3e, 0x4b, 0xc6, 0xd2, 0x79, 0x20, 0x9a, 0xdb, 0xc0, 0xfe, 0x78, 0xcd, 0x5a, 0xf4,
    0x1f, 0xdd, 0xa8, 0x33, 0x88, 0x07, 0xc7, 0x31, 0xb1, 0x12, 0x10, 0x59, 0x27, 0x80, 0xec, 0x5f,
    0x60, 0x51, 0x7f, 0xa9, 0x19, 0xb5, 0x4a, 0x0d, 0x2d, 0xe5, 0x7a, 0x9f, 0x93, 0xc9, 0x9c, 0xef,
    0xa0, 0xe0, 0x3b, 0x4d, 0xae, 0x2a, 0xf5, 0xb0, 0xc8, 0xeb, 0xbb, 0x3c, 0x83, 0x53, 0x99, 0x61,
    0x17, 0x2b, 0x04, 0x7e, 0xba, 0x77, 0xd6, 0x26, 0xe1, 0x69, 0x14, 0x63, 0x55, 0x21, 0x0c, 0x7d,
};

static const uint8_t kSbox[256] = {
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
};

static const uint8_t kRcon[11] = {
    0x8d, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36,
};

inline uint8_t xtime(uint8_t x) {
    return static_cast<uint8_t>((x << 1) ^ (((x >> 7) & 1) * 0x1b));
}

inline uint8_t gmul(uint8_t x, uint8_t y) {
    uint8_t res = 0;
    for (int i = 0; i < 8; ++i) {
        if (y & 1) res ^= x;
        x = xtime(x);
        y >>= 1;
    }
    return res;
}

void aes_key_expansion(const uint8_t key[16], uint8_t rk[176]) {
    std::memcpy(rk, key, 16);
    for (int i = 4; i < 44; ++i) {
        uint8_t tmp[4];
        std::memcpy(tmp, rk + (i - 1) * 4, 4);
        if (i % 4 == 0) {
            const uint8_t t = tmp[0];
            tmp[0] = kSbox[tmp[1]] ^ kRcon[i / 4];
            tmp[1] = kSbox[tmp[2]];
            tmp[2] = kSbox[tmp[3]];
            tmp[3] = kSbox[t];
        }
        for (int j = 0; j < 4; ++j) rk[i * 4 + j] = rk[(i - 4) * 4 + j] ^ tmp[j];
    }
}

void inv_shift_rows(uint8_t s[16]) {
    uint8_t t;
    t = s[13]; s[13] = s[9]; s[9] = s[5]; s[5] = s[1]; s[1] = t;
    t = s[2]; s[2] = s[10]; s[10] = t;
    t = s[6]; s[6] = s[14]; s[14] = t;
    t = s[3]; s[3] = s[7]; s[7] = s[11]; s[11] = s[15]; s[15] = t;
}

void inv_mix_columns(uint8_t s[16]) {
    for (int c = 0; c < 4; ++c) {
        uint8_t* col = s + c * 4;
        const uint8_t a = col[0], b = col[1], d = col[2], e = col[3];
        col[0] = gmul(a, 0x0e) ^ gmul(b, 0x0b) ^ gmul(d, 0x0d) ^ gmul(e, 0x09);
        col[1] = gmul(a, 0x09) ^ gmul(b, 0x0e) ^ gmul(d, 0x0b) ^ gmul(e, 0x0d);
        col[2] = gmul(a, 0x0d) ^ gmul(b, 0x09) ^ gmul(d, 0x0e) ^ gmul(e, 0x0b);
        col[3] = gmul(a, 0x0b) ^ gmul(b, 0x0d) ^ gmul(d, 0x09) ^ gmul(e, 0x0e);
    }
}

void aes_decrypt_block(const uint8_t in[16], uint8_t out[16], const uint8_t rk[176]) {
    uint8_t s[16];
    std::memcpy(s, in, 16);
    for (int i = 0; i < 16; ++i) s[i] ^= rk[10 * 16 + i];
    for (int r = 9; r >= 1; --r) {
        inv_shift_rows(s);
        for (int i = 0; i < 16; ++i) s[i] = kInvSbox[s[i]] ^ rk[r * 16 + i];
        inv_mix_columns(s);
    }
    inv_shift_rows(s);
    for (int i = 0; i < 16; ++i) out[i] = kInvSbox[s[i]] ^ rk[i];
}

std::string sanitize_tsv(std::string s) {
    std::replace(s.begin(), s.end(), '\t', ' ');
    std::replace(s.begin(), s.end(), '\n', ' ');
    std::replace(s.begin(), s.end(), '\r', ' ');
    return s;
}

std::string extract_attr(const std::string& line, const std::string& key) {
    const std::string needle = key + "=";
    size_t pos = line.find(needle);
    if (pos == std::string::npos) return "";
    pos += needle.size();
    if (pos >= line.size()) return "";
    if (line[pos] == '"') {
        const size_t end = line.find('"', pos + 1);
        if (end == std::string::npos) return "";
        return line.substr(pos + 1, end - pos - 1);
    }
    const size_t end = line.find(',', pos);
    return end == std::string::npos ? line.substr(pos) : line.substr(pos, end - pos);
}

bool parse_hex_iv(const std::string& hex_in, uint8_t out[16]) {
    std::string h = to_lower(trim(hex_in));
    if (h.rfind("0x", 0) == 0) h = h.substr(2);
    if (h.empty()) return false;
    while (h.size() < 32) h.insert(h.begin(), '0');
    if (h.size() > 32) h = h.substr(h.size() - 32);
    auto hv = [](char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        return -1;
    };
    for (int i = 0; i < 16; ++i) {
        const int hi = hv(h[i * 2]);
        const int lo = hv(h[i * 2 + 1]);
        if (hi < 0 || lo < 0) return false;
        out[i] = static_cast<uint8_t>((hi << 4) | lo);
    }
    return true;
}

void sequence_to_iv(int64_t seq, uint8_t out[16]) {
    std::memset(out, 0, 16);
    for (int i = 0; i < 8; ++i) {
        out[15 - i] = static_cast<uint8_t>((static_cast<uint64_t>(seq) >> (i * 8)) & 0xFFU);
    }
}

bool download_media_playlist_to_file(
    const HlsPlaylist& pl,
    const HeaderMap& headers,
    int64_t download_id,
    int32_t threads,
    const std::string& tmp_dir,
    const std::string& merged_path,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    SpeedLimiter& item_limiter,
    SpeedLimiter* global_limiter,
    const std::function<void(int64_t done_segs, int64_t total_segs, int64_t bytes)>& on_seg_progress,
    std::string& out_error
) {
    std::error_code ec;
    std::filesystem::create_directories(tmp_dir, ec);

    bool has_key = false;
    uint8_t aes_key[16]{};
    bool has_explicit_iv = false;
    uint8_t explicit_iv[16]{};

    if (pl.encrypted) {
        const std::string method = to_lower(pl.key_method);
        if (method != "aes-128" || pl.key_uri.empty()) {
            out_error = "unsupported HLS encryption method: " + pl.key_method;
            return false;
        }
        std::string key_body;
        HttpResponse kresp;
        if (!http_fetch_text(download_id, pl.key_uri, headers, cancel_token, key_body, &kresp) ||
            key_body.size() != 16) {
            out_error = "failed to fetch valid 16-byte AES-128 HLS key";
            return false;
        }
        std::memcpy(aes_key, key_body.data(), 16);
        has_key = true;
        if (!pl.key_iv_hex.empty()) {
            has_explicit_iv = parse_hex_iv(pl.key_iv_hex, explicit_iv);
        }
    }

    const bool has_init = !pl.init_url.empty();
    std::vector<std::string> urls;
    urls.reserve(pl.segments.size() + (has_init ? 1 : 0));
    if (has_init) urls.push_back(pl.init_url);
    for (const auto& s : pl.segments) urls.push_back(s);

    const size_t total = urls.size();
    if (total == 0) {
        out_error = "HLS playlist contains 0 segments";
        return false;
    }

    std::vector<std::string> seg_files(total);
    for (size_t i = 0; i < total; ++i) {
        seg_files[i] = tmp_dir + "/seg_" + std::to_string(i) + ".bin";
    }

    std::atomic<size_t> next_idx{0};
    std::atomic<int64_t> done_segs{0};
    std::atomic<int64_t> total_bytes{0};
    std::atomic<bool> failed{false};
    std::mutex err_mutex;

    const int32_t worker_count = std::clamp<int32_t>(threads, 1, 16);
    std::vector<std::thread> workers;
    workers.reserve(worker_count);
    for (int32_t w = 0; w < worker_count; ++w) {
        workers.emplace_back([&]() {
            while (!failed.load() && !(cancel_token && cancel_token->load())) {
                const size_t idx = next_idx.fetch_add(1);
                if (idx >= total) break;

                if (file_exists_on_disk(seg_files[idx]) && file_size_bytes(seg_files[idx]) > 0) {
                    done_segs.fetch_add(1);
                    continue;
                }

                const bool enc_seg = has_key && (!has_init || idx > 0);
                const std::string write_path = enc_seg ? (tmp_dir + "/enc_" + std::to_string(idx) + ".bin") : seg_files[idx];
                std::ofstream out(write_path, std::ios::binary | std::ios::trunc);
                if (!out.is_open()) {
                    std::lock_guard<std::mutex> lock(err_mutex);
                    if (!failed.exchange(true)) out_error = "cannot create HLS segment file";
                    return;
                }

                HttpRequest req;
                req.download_id = download_id;
                req.method = "GET";
                req.url = urls[idx];
                req.headers = headers;

                const HttpResponse resp = http_execute(
                    req,
                    cancel_token,
                    [&](const uint8_t* data, size_t len) -> bool {
                        if (failed.load() || (cancel_token && cancel_token->load())) return false;
                        item_limiter.throttle(len, cancel_token);
                        if (global_limiter) global_limiter->throttle(len, cancel_token);
                        out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(len));
                        if (!out.good()) return false;
                        total_bytes.fetch_add(static_cast<int64_t>(len));
                        return true;
                    }
                );
                out.flush();
                out.close();

                if (cancel_token && cancel_token->load()) return;
                if (resp.error_code != 0 || resp.status_code >= 400) {
                    std::lock_guard<std::mutex> lock(err_mutex);
                    if (!failed.exchange(true)) {
                        out_error = "HLS segment " + std::to_string(idx) + " failed: HTTP " + std::to_string(resp.status_code);
                    }
                    return;
                }

                if (enc_seg) {
                    uint8_t iv[16]{};
                    if (has_explicit_iv) {
                        std::memcpy(iv, explicit_iv, 16);
                    } else {
                        const int64_t seq = pl.media_sequence + static_cast<int64_t>(has_init ? idx - 1 : idx);
                        sequence_to_iv(seq, iv);
                    }
                    const int64_t dec = aes128_cbc_decrypt_file(write_path, seg_files[idx], aes_key, iv);
                    std::filesystem::remove(write_path, ec);
                    if (dec < 0) {
                        std::lock_guard<std::mutex> lock(err_mutex);
                        if (!failed.exchange(true)) out_error = "AES-128 decrypt failed for HLS segment " + std::to_string(idx);
                        return;
                    }
                }

                const int64_t d = done_segs.fetch_add(1) + 1;
                if (on_seg_progress) on_seg_progress(d, static_cast<int64_t>(total), total_bytes.load());
            }
        });
    }
    for (auto& w : workers) w.join();

    if (cancel_token && cancel_token->load()) return false;
    if (failed.load()) return false;

    const int64_t merged = merge_segment_files(merged_path, seg_files);
    std::filesystem::remove_all(tmp_dir, ec);
    if (merged < 0) {
        out_error = "failed to merge HLS segments";
        return false;
    }
    return true;
}

} // namespace

// ---- AES-128-CBC Decrypt ----
int64_t aes128_cbc_decrypt(const uint8_t* data, size_t data_len,
                           const uint8_t key[16], const uint8_t iv[16],
                           uint8_t* out_data, bool unpad_pkcs7) {
    if (!data || !key || !iv || !out_data || data_len == 0 || (data_len % 16) != 0) return -1;
    uint8_t rk[176];
    aes_key_expansion(key, rk);

    uint8_t prev[16];
    std::memcpy(prev, iv, 16);
    for (size_t off = 0; off < data_len; off += 16) {
        uint8_t dec[16];
        aes_decrypt_block(data + off, dec, rk);
        for (int i = 0; i < 16; ++i) out_data[off + i] = dec[i] ^ prev[i];
        std::memcpy(prev, data + off, 16);
    }

    size_t final_len = data_len;
    if (unpad_pkcs7) {
        const uint8_t pad = out_data[data_len - 1];
        if (pad >= 1 && pad <= 16 && pad <= data_len) {
            bool valid = true;
            for (size_t i = 0; i < pad; ++i) {
                if (out_data[data_len - 1 - i] != pad) {
                    valid = false;
                    break;
                }
            }
            if (valid) final_len -= pad;
        }
    }
    return static_cast<int64_t>(final_len);
}

int64_t aes128_cbc_decrypt_file(const std::string& in_path, const std::string& out_path,
                                const uint8_t key[16], const uint8_t iv[16]) {
    std::ifstream in(in_path, std::ios::binary | std::ios::ate);
    if (!in.is_open()) return -2;
    const auto sz = static_cast<size_t>(in.tellg());
    if (sz == 0 || (sz % 16) != 0) return -3;
    in.seekg(0, std::ios::beg);
    std::vector<uint8_t> cipher(sz);
    if (!in.read(reinterpret_cast<char*>(cipher.data()), static_cast<std::streamsize>(sz))) return -4;
    std::vector<uint8_t> plain(sz);
    const int64_t plain_len = aes128_cbc_decrypt(cipher.data(), sz, key, iv, plain.data(), true);
    if (plain_len < 0) return plain_len;
    std::ofstream out(out_path, std::ios::binary | std::ios::trunc);
    if (!out.is_open()) return -5;
    out.write(reinterpret_cast<const char*>(plain.data()), static_cast<std::streamsize>(plain_len));
    return out.good() ? plain_len : -6;
}

// ---- HLS .m3u8 Parser ----
bool parse_hls_playlist(const std::string& text, const std::string& base_url, HlsPlaylist& out) {
    out = HlsPlaylist{};
    if (text.empty()) return false;

    std::istringstream iss(text);
    std::string raw;
    std::vector<std::string> lines;
    while (std::getline(iss, raw)) {
        const std::string t = trim(raw);
        if (!t.empty()) lines.push_back(t);
    }
    if (lines.empty()) return false;

    for (const auto& l : lines) {
        if (l.rfind("#EXT-X-STREAM-INF:", 0) == 0) {
            out.is_master = true;
            break;
        }
    }

    if (out.is_master) {
        for (size_t i = 0; i < lines.size(); ++i) {
            const auto& l = lines[i];
            if (l.rfind("#EXT-X-MEDIA:", 0) == 0) {
                if (to_lower(extract_attr(l, "TYPE")) == "audio") {
                    const std::string uri = extract_attr(l, "URI");
                    if (!uri.empty()) {
                        HlsAudioTrack tr;
                        tr.name = sanitize_tsv(extract_attr(l, "NAME"));
                        if (tr.name.empty()) tr.name = "Audio Track";
                        tr.language = sanitize_tsv(extract_attr(l, "LANGUAGE"));
                        if (tr.language.empty()) tr.language = "und";
                        tr.url = resolve_url(base_url, uri);
                        out.audio_tracks.push_back(std::move(tr));
                    }
                }
            } else if (l.rfind("#EXT-X-STREAM-INF:", 0) == 0) {
                HlsVariant v;
                v.resolution = sanitize_tsv(extract_attr(l, "RESOLUTION"));
                if (v.resolution.empty()) v.resolution = "Auto";
                v.bandwidth = std::strtoll(extract_attr(l, "BANDWIDTH").c_str(), nullptr, 10);
                v.codecs = sanitize_tsv(extract_attr(l, "CODECS"));
                if (v.codecs.empty()) v.codecs = "HLS";
                for (size_t j = i + 1; j < lines.size(); ++j) {
                    if (lines[j].front() != '#') {
                        v.url = resolve_url(base_url, lines[j]);
                        out.variants.push_back(std::move(v));
                        i = j;
                        break;
                    }
                }
            }
        }
        return !out.variants.empty();
    }

    double total_sec = 0.0;
    for (const auto& l : lines) {
        if (l.rfind("#EXTINF:", 0) == 0) {
            std::string num = l.substr(8);
            const size_t comma = num.find(',');
            if (comma != std::string::npos) num = num.substr(0, comma);
            total_sec += std::strtod(num.c_str(), nullptr);
        } else if (l.rfind("#EXT-X-MEDIA-SEQUENCE:", 0) == 0) {
            out.media_sequence = std::strtoll(l.substr(22).c_str(), nullptr, 10);
        } else if (l.rfind("#EXT-X-KEY:", 0) == 0) {
            const std::string method = to_lower(extract_attr(l, "METHOD"));
            if (!method.empty() && method != "none") {
                out.encrypted = true;
                out.key_method = sanitize_tsv(extract_attr(l, "METHOD"));
                const std::string uri = extract_attr(l, "URI");
                if (!uri.empty()) out.key_uri = resolve_url(base_url, uri);
                out.key_iv_hex = sanitize_tsv(extract_attr(l, "IV"));
            }
        } else if (l.rfind("#EXT-X-MAP:", 0) == 0) {
            const std::string uri = extract_attr(l, "URI");
            if (!uri.empty()) out.init_url = resolve_url(base_url, uri);
        } else if (l.front() != '#') {
            out.segments.push_back(resolve_url(base_url, l));
        }
    }
    out.duration_sec = static_cast<int64_t>(std::llround(total_sec));
    return !out.segments.empty();
}

std::string format_hls_playlist_tsv(const HlsPlaylist& pl) {
    std::ostringstream oss;
    if (pl.is_master) {
        oss << "TYPE\tMASTER\n";
        for (const auto& v : pl.variants) {
            oss << "VARIANT\t" << v.resolution << '\t' << v.bandwidth << '\t' << v.codecs << '\t' << v.url << '\n';
        }
        for (const auto& a : pl.audio_tracks) {
            oss << "AUDIO\t" << a.name << '\t' << a.language << '\t' << a.url << '\n';
        }
        return oss.str();
    }
    oss << "TYPE\tMEDIA\t" << pl.duration_sec << '\t' << (pl.encrypted ? 1 : 0) << '\n';
    if (pl.media_sequence > 0) oss << "SEQ\t" << pl.media_sequence << '\n';
    if (!pl.key_method.empty() && !pl.key_uri.empty()) {
        oss << "KEY\t" << pl.key_method << '\t' << pl.key_uri << '\t' << pl.key_iv_hex << '\n';
    }
    if (!pl.init_url.empty()) oss << "INIT\t" << pl.init_url << '\n';
    for (const auto& s : pl.segments) oss << "SEG\t" << s << '\n';
    return oss.str();
}

// ---- Full HLS Download Runtime ----
HttpDownloadResult run_hls_download(
    HlsDownloadOptions opts,
    const std::shared_ptr<std::atomic_bool>& cancel_token,
    const std::function<void(const DownloadProgressSnapshot&)>& on_progress,
    SpeedLimiter* global_limiter
) {
    HttpDownloadResult result;
    if (opts.url.empty() || opts.folder.empty()) {
        result.error_code = -1;
        result.error_message = "invalid HLS URL or folder";
        return result;
    }

    HeaderMap headers = opts.headers;
    if (!opts.user_agent.empty() && headers.find("User-Agent") == headers.end()) {
        headers["User-Agent"] = trim(opts.user_agent);
    }
    if (!opts.referer.empty() && headers.find("Referer") == headers.end()) {
        headers["Referer"] = trim(opts.referer);
    }

    std::string playlist_text;
    HttpResponse pl_resp;
    if (!http_fetch_text(opts.download_id, opts.url, headers, cancel_token, playlist_text, &pl_resp)) {
        result.error_code = pl_resp.error_code != 0 ? pl_resp.error_code : pl_resp.status_code;
        result.error_message = "failed to fetch HLS playlist";
        return result;
    }

    HlsPlaylist pl;
    if (!parse_hls_playlist(playlist_text, pl_resp.final_url.empty() ? opts.url : pl_resp.final_url, pl)) {
        result.error_code = -2;
        result.error_message = "invalid HLS playlist";
        return result;
    }

    std::string audio_playlist_url;
    if (pl.is_master) {
        if (!pl.audio_tracks.empty()) audio_playlist_url = pl.audio_tracks.front().url;
        std::sort(pl.variants.begin(), pl.variants.end(),
                  [](const HlsVariant& a, const HlsVariant& b) { return a.bandwidth > b.bandwidth; });
        const std::string variant_url = pl.variants.front().url;
        if (!http_fetch_text(opts.download_id, variant_url, headers, cancel_token, playlist_text, &pl_resp)) {
            result.error_code = -3;
            result.error_message = "failed to fetch HLS variant playlist";
            return result;
        }
        if (!parse_hls_playlist(playlist_text, pl_resp.final_url.empty() ? variant_url : pl_resp.final_url, pl) || pl.is_master) {
            result.error_code = -4;
            result.error_message = "failed to resolve HLS media segments";
            return result;
        }
    }

    std::error_code ec;
    std::filesystem::create_directories(opts.folder, ec);
    std::string out_name = opts.filename.empty() ? "stream.ts" : sanitize_filename(opts.filename);
    const std::string lower_name = to_lower(out_name);
    if (lower_name.size() > 5 && lower_name.substr(lower_name.size() - 5) == ".m3u8") {
        out_name = out_name.substr(0, out_name.size() - 5) + ".ts";
    } else if (out_name.find('.') == std::string::npos) {
        out_name += ".ts";
    }

    const std::string resolved_path = resolve_duplicate_path(opts.folder, out_name, opts.duplicate_strategy);
    if (resolved_path.empty()) {
        result.error_code = 1;
        result.error_message = "aborted: file already exists";
        return result;
    }

    SpeedLimiter item_limiter(opts.speed_limit_bps);
    std::string err;
    const bool ok = download_media_playlist_to_file(
        pl, headers, opts.download_id, opts.threads,
        resolved_path + ".hls_tmp", resolved_path, cancel_token,
        item_limiter, global_limiter,
        [&](int64_t done, int64_t total, int64_t bytes) {
            if (!on_progress) return;
            DownloadProgressSnapshot snap;
            snap.downloaded = done;
            snap.total = total;
            snap.status_text = std::to_string(done) + "/" + std::to_string(total) + " segs (" + std::to_string(bytes) + " B)";
            on_progress(snap);
        },
        err
    );

    if (cancel_token && cancel_token->load()) {
        result.cancelled = true;
        return result;
    }
    if (!ok) {
        result.error_code = -10;
        result.error_message = err;
        return result;
    }

    std::string output_path = resolved_path;

    // Optional separate HLS audio track download + local FFmpegKit mux
    if (!audio_playlist_url.empty() && !(cancel_token && cancel_token->load())) {
        std::string a_text;
        HttpResponse a_resp;
        if (http_fetch_text(opts.download_id, audio_playlist_url, headers, cancel_token, a_text, &a_resp)) {
            HlsPlaylist a_pl;
            if (parse_hls_playlist(a_text, a_resp.final_url.empty() ? audio_playlist_url : a_resp.final_url, a_pl) && !a_pl.is_master) {
                const std::string audio_merged = resolved_path + ".hls_audio.ts";
                std::string a_err;
                if (download_media_playlist_to_file(
                        a_pl, headers, opts.download_id, std::max<int32_t>(1, opts.threads / 2),
                        resolved_path + ".hls_aud_tmp", audio_merged, cancel_token,
                        item_limiter, global_limiter, nullptr, a_err)) {
                    const size_t dot = resolved_path.rfind('.');
                    const std::string base = dot != std::string::npos ? resolved_path.substr(0, dot) : resolved_path;
                    const std::string muxed_mp4 = base + ".mp4";
                    if (call_ffmpeg_merge_va(resolved_path, audio_merged, muxed_mp4) && file_exists_on_disk(muxed_mp4)) {
                        std::filesystem::remove(resolved_path, ec);
                        output_path = muxed_mp4;
                    }
                    std::filesystem::remove(audio_merged, ec);
                }
            }
        }
    }

    // Optional local FFmpegKit .ts -> .mp4 remux
    if (opts.remux_to_mp4 && !(cancel_token && cancel_token->load())) {
        const std::string lo = to_lower(output_path);
        if (lo.size() > 3 && lo.substr(lo.size() - 3) == ".ts") {
            const std::string mp4_path = output_path.substr(0, output_path.size() - 3) + ".mp4";
            if (call_ffmpeg_remux(output_path, mp4_path) && file_exists_on_disk(mp4_path)) {
                std::filesystem::remove(output_path, ec);
                output_path = mp4_path;
            }
        }
    }

    result.ok = true;
    result.final_path = output_path;
    result.final_name = std::filesystem::path(output_path).filename().string();
    result.total_bytes = std::max<int64_t>(0, file_size_bytes(output_path));
    return result;
}

} // namespace ndm::core

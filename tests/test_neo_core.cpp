#include "neo/adblock_engine.hpp"
#include "neo/engine.hpp"
#include "neo/filename_util.hpp"
#include "neo/hls_parser.hpp"
#include "neo/json.hpp"
#include "neo/part_splitter.hpp"
#include "neo/sha256.hpp"
#include "neo/storage.hpp"
#include "neo/update_checker.hpp"

#include <algorithm>
#include <cassert>
#include <chrono>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <sstream>
#include <string>
#include <vector>

namespace fs = std::filesystem;

namespace {

int g_tests_passed = 0;

#define CHECK(cond)                                                                           \
    do {                                                                                      \
        if (!(cond)) {                                                                        \
            std::cerr << "FAILED at line " << __LINE__ << ": " << #cond << "\n";              \
            std::abort();                                                                     \
        }                                                                                     \
    } while (0)

class MockHttpClient : public neo::HttpClient {
public:
    std::map<std::string, std::string> payloads;
    std::map<std::string, std::string> content_types;
    std::map<std::string, std::string> content_dispositions;
    std::map<std::string, std::string> etags;
    bool supports_ranges = true;

    neo::HttpResponseMeta head(const neo::HttpRequest& req,
                               const std::atomic<bool>*) override {
        neo::HttpResponseMeta meta;
        auto it = payloads.find(req.url);
        if (it == payloads.end()) {
            meta.status_code = 404;
            meta.error = "Not Found";
            return meta;
        }
        meta.status_code = 200;
        meta.effective_url = req.url;
        meta.content_length = static_cast<int64_t>(it->second.size());
        meta.supports_ranges = supports_ranges;
        if (content_types.count(req.url)) meta.content_type = content_types[req.url];
        if (content_dispositions.count(req.url)) meta.content_disposition = content_dispositions[req.url];
        if (etags.count(req.url)) meta.etag = etags[req.url];
        return meta;
    }

    neo::HttpResponseMeta stream(const neo::HttpRequest& req,
                                 const neo::HttpHeaderCallback& on_headers,
                                 const neo::HttpDataCallback& on_data,
                                 const std::atomic<bool>* cancel_flag) override {
        neo::HttpResponseMeta meta;
        auto it = payloads.find(req.url);
        if (it == payloads.end()) {
            meta.status_code = 404;
            meta.error = "Not Found";
            return meta;
        }
        const std::string& body = it->second;
        int64_t start = 0;
        int64_t end = static_cast<int64_t>(body.size()) - 1;
        bool is_range = false;

        auto rit = req.headers.find("Range");
        if (supports_ranges && rit != req.headers.end() && rit->second.rfind("bytes=", 0) == 0) {
            is_range = true;
            std::string spec = rit->second.substr(6);
            size_t dash = spec.find('-');
            if (dash != std::string::npos) {
                start = std::stoll(spec.substr(0, dash));
                std::string end_s = spec.substr(dash + 1);
                if (!end_s.empty()) end = std::min<int64_t>(end, static_cast<int64_t>(std::stoll(end_s)));
            }
        }

        meta.status_code = is_range ? 206 : 200;
        meta.effective_url = req.url;
        meta.content_length = (end >= start) ? (end - start + 1) : 0;
        meta.supports_ranges = supports_ranges;

        if (on_headers && !on_headers(meta)) return meta;

        const size_t chunk = 64 * 1024;
        for (int64_t pos = start; pos <= end; pos += static_cast<int64_t>(chunk)) {
            if (cancel_flag && cancel_flag->load()) {
                meta.error = "canceled";
                return meta;
            }
            size_t len = static_cast<size_t>(std::min<int64_t>(chunk, end - pos + 1));
            if (on_data && !on_data(reinterpret_cast<const uint8_t*>(body.data() + pos), len)) {
                return meta;
            }
        }
        return meta;
    }
};

void test_sha256() {
    CHECK(neo::Sha256::hash_string("") ==
          "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
    CHECK(neo::Sha256::hash_string("abc") ==
          "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
    CHECK(neo::Sha256::hash_string("hello world") ==
          "b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9");
    ++g_tests_passed;
}

void test_filename_and_url_utils() {
    CHECK(neo::decode_content_disposition_filename("attachment; filename=\"video file.mp4\"") == "video file.mp4");
    CHECK(neo::decode_content_disposition_filename("attachment; filename*=UTF-8''my%20movie.mkv") == "my movie.mkv");
    CHECK(neo::sanitize_filename("a/b:c*d?e.mp4") == "a_b_c_d_e.mp4");
    CHECK(neo::sanitize_filename("..") == "download");
    CHECK(neo::is_valid_filename("movie.mp4"));
    CHECK(!neo::is_valid_filename("../evil.sh"));
    CHECK(neo::extract_host("https://Sub.Example.COM:8443/path/file.mp4") == "sub.example.com");
    CHECK(neo::is_hls_url("https://cdn.example.com/live/master.m3u8?token=123"));
    CHECK(!neo::is_hls_url("https://cdn.example.com/video.mp4"));
    CHECK(neo::resolve_url("https://cdn.example.com/hls/master.m3u8", "seg_001.ts") ==
          "https://cdn.example.com/hls/seg_001.ts");
    CHECK(neo::resolve_url("https://cdn.example.com/hls/master.m3u8", "/abs/seg.ts") ==
          "https://cdn.example.com/abs/seg.ts");
    ++g_tests_passed;
}

void test_json_roundtrip() {
    neo::JsonValue::Object obj;
    obj["name"] = "Neo \"v2\"";
    obj["count"] = 42;
    obj["ok"] = true;
    obj["nested"] = neo::JsonValue::Array{1, "two", nullptr};

    std::string dumped = neo::JsonValue(obj).dump(true);
    auto parsed = neo::JsonValue::parse(dumped);
    CHECK(parsed.has_value());
    CHECK(parsed->get_string("name") == "Neo \"v2\"");
    CHECK(parsed->get_int("count") == 42);
    CHECK(parsed->get_bool("ok") == true);
    CHECK(parsed->get("nested")->is_array());
    CHECK(parsed->get("nested")->as_array().size() == 3);
    ++g_tests_passed;
}

void test_part_splitter() {
    auto parts = neo::create_initial_parts(1024 * 1024, 4, 128 * 1024);
    CHECK(parts.size() == 4);
    CHECK(parts.front().from == 0);
    CHECK(parts.back().to == (1024 * 1024) - 1);

    auto child = neo::split_largest_part(parts, 64 * 1024);
    CHECK(child.has_value());
    CHECK(parts.size() == 5);
    CHECK(parts[0].to + 1 == child->from);
    ++g_tests_passed;
}

void test_adblock_engine() {
    neo::AdBlockEngine ad;
    const char* rules =
        "# comment\n"
        "0.0.0.0 ads.example.com\n"
        "||tracker.bad.net^\n"
        "@@||safe.tracker.bad.net^\n"
        "! abp comment\n";
    size_t added = ad.load_rules_text(rules);
    CHECK(added == 3);
    CHECK(ad.should_block("https://ads.example.com/banner.js"));
    CHECK(ad.should_block("https://sub.tracker.bad.net/pixel"));
    CHECK(!ad.should_block("https://safe.tracker.bad.net/ok"));
    CHECK(!ad.should_block("https://github.com/Athrav2001"));
    ++g_tests_passed;
}

void test_hls_parser() {
    const char* master =
        "#EXTM3U\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360\n"
        "low/prog.m3u8\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1920x1080\n"
        "hd/prog.m3u8\n";
    auto mpl = neo::parse_hls_playlist(master, "https://video.example.com/stream/master.m3u8");
    CHECK(mpl.is_master);
    CHECK(mpl.variants.size() == 2);
    CHECK(neo::select_best_hls_variant(mpl) == "https://video.example.com/stream/hd/prog.m3u8");

    const char* media =
        "#EXTM3U\n"
        "#EXT-X-TARGETDURATION:6\n"
        "#EXT-X-MAP:URI=\"init.mp4\"\n"
        "#EXTINF:6.0,\n"
        "seg0.m4s\n"
        "#EXTINF:5.5,\n"
        "seg1.m4s\n"
        "#EXT-X-ENDLIST\n";
    auto pl = neo::parse_hls_playlist(media, "https://video.example.com/stream/hd/prog.m3u8");
    CHECK(!pl.is_master);
    CHECK(pl.is_vod);
    CHECK(pl.init_map_uri == "https://video.example.com/stream/hd/init.mp4");
    CHECK(pl.segments.size() == 2);
    CHECK(pl.segments[1].uri == "https://video.example.com/stream/hd/seg1.m4s");
    ++g_tests_passed;
}

void test_update_checker() {
    CHECK(neo::compare_versions("1.2.3", "v1.10.0") < 0);
    CHECK(neo::compare_versions("v2.0.0", "2.0.0") == 0);
    CHECK(neo::compare_versions("2.1.0", "2.0.9") > 0);

    const char* release_json = R"({
      "tag_name": "v2.1.0",
      "name": "Neo 2.1.0",
      "body": "Bug fixes",
      "assets": [
        {"name": "neo-arm64-v8a.apk", "browser_download_url": "https://example.com/neo-arm64-v8a.apk", "size": 12345},
        {"name": "neo-arm64-v8a.apk.sha256", "browser_download_url": "https://example.com/neo-arm64-v8a.apk.sha256", "size": 90}
      ]
    })";
    auto info = neo::parse_github_release_json(release_json, "2.0.0", "arm64-v8a");
    CHECK(info.available);
    CHECK(info.latest_version == "v2.1.0");
    CHECK(info.apk_name == "neo-arm64-v8a.apk");
    CHECK(!info.sha256_url.empty());

    std::string digest = neo::extract_sha256_from_text(
        "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD  neo-arm64-v8a.apk\n");
    CHECK(digest == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
    ++g_tests_passed;
}

void test_multipart_http_and_hls_engine() {
    auto tmp_dir = fs::temp_directory_path() / "neo_downloader_2_test";
    std::error_code ec;
    fs::remove_all(tmp_dir, ec);
    fs::create_directories(tmp_dir, ec);

    auto http = std::make_shared<MockHttpClient>();

    // Prepare 1.2 MiB deterministic binary payload for multi-connection HTTP test.
    std::string big_data(1200 * 1024, '\0');
    for (size_t i = 0; i < big_data.size(); ++i) {
        big_data[i] = static_cast<char>((i * 31 + 7) & 0xff);
    }
    const std::string expected_sha = neo::Sha256::hash_string(big_data);
    http->payloads["https://mock.local/file.bin"] = big_data;
    http->etags["https://mock.local/file.bin"] = "\"etag-1\"";

    // Prepare HLS master + media + segments.
    http->payloads["https://mock.local/video/master.m3u8"] =
        "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000000\nmedia.m3u8\n";
    http->payloads["https://mock.local/video/media.m3u8"] =
        "#EXTM3U\n#EXT-X-MAP:URI=\"init.bin\"\n#EXTINF:2.0,\nseg0.ts\n#EXTINF:2.0,\nseg1.ts\n#EXT-X-ENDLIST\n";
    http->payloads["https://mock.local/video/init.bin"] = "INIT";
    http->payloads["https://mock.local/video/seg0.ts"] = "PART0-";
    http->payloads["https://mock.local/video/seg1.ts"] = "PART1";

    neo::DownloadConfig cfg;
    cfg.default_thread_count = 4;
    cfg.min_part_size_bytes = 128 * 1024;
    cfg.auto_remux_hls_to_mp4 = false;

    neo::NeoEngine engine((tmp_dir / "state").string(), http, cfg);
    std::string dl_dir = (tmp_dir / "downloads").string();

    int64_t id_http = engine.add_download("https://mock.local/file.bin", dl_dir, "file.bin");
    int64_t id_hls = engine.add_download("https://mock.local/video/master.m3u8", dl_dir, "clip.ts");

    engine.wait_idle();

    auto snap_http = engine.get_snapshot(id_http);
    CHECK(snap_http.has_value());
    CHECK(snap_http->status == neo::DownloadStatus::Completed);
    CHECK(neo::Sha256::verify_file(dl_dir + "/file.bin", expected_sha));

    auto snap_hls = engine.get_snapshot(id_hls);
    CHECK(snap_hls.has_value());
    CHECK(snap_hls->status == neo::DownloadStatus::Completed);

    std::string hls_bytes;
    CHECK(neo::read_entire_file(dl_dir + "/clip.ts", hls_bytes));
    CHECK(hls_bytes == "INITPART0-PART1");

    // Verify JSON snapshot output is valid JSON.
    auto snaps_json = neo::JsonValue::parse(engine.snapshots_as_json());
    CHECK(snaps_json.has_value() && snaps_json->is_array() && snaps_json->as_array().size() == 2);

    fs::remove_all(tmp_dir, ec);
    ++g_tests_passed;
}

} // namespace

int main() {
    test_sha256();
    test_filename_and_url_utils();
    test_json_roundtrip();
    test_part_splitter();
    test_adblock_engine();
    test_hls_parser();
    test_update_checker();
    test_multipart_http_and_hls_engine();

    std::cout << "ALL " << g_tests_passed << " NEO CORE TEST SUITES PASSED!\n";
    return 0;
}

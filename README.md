# Neo Downloader 2 (C++20)

Full **C++20** recreation of [Neo-downloader](https://github.com/Athrav2001/Neo-downloader) with an **Android NDK + CMake + JNI** architecture and Jetpack Compose Android UI.

## Architecture

- **`core/`** — Pure **C++20** static library (`neo_core`), zero heavy third-party native dependencies:
  - **Multi-connection HTTP downloader** (`http_downloader.hpp/cpp`) with dynamic byte-range part splitting (`part_splitter.hpp/cpp`), ETag/Last-Modified resume validation, per-part retries, and POSIX `pwrite()` lock-free disk writes.
  - **HLS (`.m3u8`) downloader** (`hls_parser.hpp/cpp`, `hls_downloader.hpp/cpp`) with master playlist variant selection, `#EXT-X-MAP` init segment handling, byte-range segments, concurrent segment fetching, and optional remux callback hook.
  - **Speed throttling** (`speed_limiter.hpp/cpp`) — thread-safe token bucket with global + per-download limits and instant cooperative cancellation.
  - **Queue Manager** (`queue_manager.hpp/cpp`) — named FIFO queues with configurable concurrency limits.
  - **Reactive Monitor** (`download_monitor.hpp/cpp`) — sliding-window speed calculation, progress percentage, and ETA snapshots.
  - **Transactional Persistence** (`storage.hpp/cpp`, `json.hpp/cpp`) — atomic write-to-temp-then-rename JSON storage for downloads, parts, and queues.
  - **AdBlocker Engine** (`adblock_engine.hpp/cpp`) — fast domain lookup supporting hosts files and ABP/uBO `||domain^` / `@@||allow^` rules.
  - **Update Checker & SHA-256** (`update_checker.hpp/cpp`, `sha256.hpp/cpp`) — pure C++20 FIPS 180-4 SHA-256 verifier and GitHub Releases JSON asset matcher.
  - **Filename & URL Utilities** (`filename_util.hpp/cpp`) — RFC 5987 `Content-Disposition` decoder, sanitization, URL resolution, and MIME extension mapping.
- **`tests/`** — CTest unit test suite verifying all core modules (`test_neo_core.cpp`).
- **`android/`** — Android NDK app shell:
  - `src/main/cpp/jni_bridge.cpp` — JNI bridge linking `neo_core` into `libneo_native.so`.
  - `NativeHttpClient.kt` — `HttpURLConnection` transport called from C++20 for native Android TLS/SNI/proxy support.
  - `MainActivity.kt` — Jetpack Compose UI with Downloads manager, Add URL dialog, Built-in Browser (with C++ AdBlock + media sniffing), and Settings.
  - `DownloadService.kt` — Foreground service for background downloads.

## Building & Testing

### C++20 Core Tests (Linux / CI)

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DNEO_BUILD_TESTS=ON
cmake --build build --parallel
ctest --test-dir build --output-on-failure -V
```

### Android APK (GitHub Actions)

GitHub Actions automatically runs:
- **`.github/workflows/cpp_tests.yml`** — builds & runs C++20 unit tests via CTest.
- **`.github/workflows/android_build_debug.yml`** — builds `arm64-v8a`, `armeabi-v7a`, and `universal` debug APKs using NDK `27.2.12479018` and CMake `3.22.1`.
- **`.github/workflows/android_build_release.yml`** — builds signed release APKs on `v*` tags using `NDM_KEYSTORE_*` secrets.

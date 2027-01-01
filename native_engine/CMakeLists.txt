cmake_minimum_required(VERSION 3.22)
project(ndm_engine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(ndm_engine SHARED
    src/aes128.cpp
    src/categories.cpp
    src/completion_actions.cpp
    src/core_utils.cpp
    src/dest_writer.cpp
    src/destination.cpp
    src/download_manager.cpp
    src/download_monitor.cpp
    src/exceptions.cpp
    src/extractors.cpp
    src/file_database.cpp
    src/file_policy.cpp
    src/ffi_shared.cpp
    src/crypto_hash.cpp
    src/download_scheduler.cpp
    src/hls_parser.cpp
    src/http_transport.cpp
    src/http_response_info.cpp
    src/http_client.cpp
    src/http_download.cpp
    src/hls_download.cpp
    src/jni_bridge.cpp
    src/keyed_lock.cpp
    src/native_logger.cpp
    src/ndm_engine.cpp
    src/ndm_runtime.cpp
    src/og_parity.cpp
    src/part_engine.cpp
    src/part_downloader.cpp
    src/queue_manager.cpp
    src/queue_domain.cpp
)

target_include_directories(ndm_engine PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
)

target_compile_options(ndm_engine PRIVATE
    -O3
    -Wall
    -Wextra
    -fvisibility=hidden
)

if(ANDROID)
    find_library(log-lib log)
    target_link_libraries(ndm_engine ${log-lib})
endif()

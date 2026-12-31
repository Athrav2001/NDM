find_package(Threads REQUIRED)

add_library(neo_core STATIC
    src/types.cpp
    src/sha256.cpp
    src/speed_limiter.cpp
    src/filename_util.cpp
    src/json.cpp
    src/storage.cpp
    src/part_splitter.cpp
    src/download_monitor.cpp
    src/http_client.cpp
    src/http_downloader.cpp
    src/hls_parser.cpp
    src/hls_downloader.cpp
    src/queue_manager.cpp
    src/adblock_engine.cpp
    src/update_checker.cpp
    src/engine.cpp
    src/c_api.cpp
)

target_include_directories(neo_core PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
)

target_compile_features(neo_core PUBLIC cxx_std_20)
target_link_libraries(neo_core PUBLIC Threads::Threads)

if(MSVC)
    target_compile_options(neo_core PRIVATE /W4)
else()
    target_compile_options(neo_core PRIVATE -Wall -Wextra -Wpedantic)
endif()

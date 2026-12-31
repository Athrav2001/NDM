cmake_minimum_required(VERSION 3.22)
project(ndm_engine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(ndm_engine SHARED
    src/aes128.cpp
    src/core_utils.cpp
    src/crypto_hash.cpp
    src/download_scheduler.cpp
    src/hls_parser.cpp
    src/ndm_engine.cpp
    src/og_parity.cpp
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

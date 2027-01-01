cmake_minimum_required(VERSION 3.22)
project(ndm_engine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Threads REQUIRED)

add_library(ndm_engine SHARED
    src/http_engine.cpp
    src/hls_engine.cpp
    src/storage_io.cpp
    src/download_runtime.cpp
    src/extractors.cpp
    src/browser_core.cpp
    src/bridge_api.cpp
    src/jni_bridge.cpp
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

target_link_libraries(ndm_engine PRIVATE Threads::Threads)

if(ANDROID)
    find_library(log-lib log)
    target_link_libraries(ndm_engine PRIVATE ${log-lib})
endif()

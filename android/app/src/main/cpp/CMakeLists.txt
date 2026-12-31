cmake_minimum_required(VERSION 3.22.1)
project(neo_native LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Reuse the pure C++20 neo_core engine from repository root.
set(NEO_BUILD_TESTS OFF CACHE BOOL "" FORCE)
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/../../../../../core ${CMAKE_CURRENT_BINARY_DIR}/neo_core_build)

add_library(neo_native SHARED
    jni_bridge.cpp
)

find_library(log-lib log)

target_link_libraries(neo_native
    neo_core
    ${log-lib}
)

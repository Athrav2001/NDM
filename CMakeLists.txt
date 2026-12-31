cmake_minimum_required(VERSION 3.22)
project(NeoDownloader2 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(NEO_BUILD_TESTS "Build C++ unit tests" ON)

add_subdirectory(core)

if(NEO_BUILD_TESTS AND NOT ANDROID)
    enable_testing()
    add_subdirectory(tests)
endif()

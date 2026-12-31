add_executable(test_neo_core test_neo_core.cpp)
target_link_libraries(test_neo_core PRIVATE neo_core)
add_test(NAME neo_core_tests COMMAND test_neo_core)

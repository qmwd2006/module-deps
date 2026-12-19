cmake_minimum_required(VERSION 3.20)
project(consumer_bad CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(module_deps_example CONFIG REQUIRED)

add_executable(consumer_bad main.cpp)
# Only depends on t2, but includes i1 -> must NOT be visible after install.
target_link_libraries(consumer_bad PRIVATE module_deps_example::code_tools_t2)

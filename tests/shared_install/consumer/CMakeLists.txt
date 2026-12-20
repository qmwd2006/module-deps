cmake_minimum_required(VERSION 3.20)
project(shared_consumer CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(sharedpkg CONFIG REQUIRED)

add_executable(shared_consumer main.cpp)
target_link_libraries(shared_consumer PRIVATE sharedpkg::code_tools_t2)
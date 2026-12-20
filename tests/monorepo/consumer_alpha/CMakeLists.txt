cmake_minimum_required(VERSION 3.20)
project(consumer_alpha CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(alpha_pkg CONFIG REQUIRED)

add_executable(consumer_alpha main.cpp)
target_link_libraries(consumer_alpha PRIVATE alpha_pkg::alpha__util)
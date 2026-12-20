cmake_minimum_required(VERSION 3.20)
project(consumer_beta CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(beta_pkg CONFIG REQUIRED)

add_executable(consumer_beta main.cpp)
target_link_libraries(consumer_beta PRIVATE beta_pkg::beta__util)
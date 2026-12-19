cmake_minimum_required(VERSION 3.20)
project(ext_consumer CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Deliberately do NOT find_package(Threads): the package's Config.cmake must
# pull it in via find_dependency(Threads) because t1 links Threads::Threads.
find_package(extpkg_demo CONFIG REQUIRED)

add_executable(ext_consumer main.cpp)
target_link_libraries(ext_consumer PRIVATE extpkg_demo::code_tools_t1)

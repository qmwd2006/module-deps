cmake_minimum_required(VERSION 3.20)
project(proto_consumer CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# No find_package(protobuf) here: the package Config must pull it in.
find_package(protopkg_demo CONFIG REQUIRED)

add_executable(proto_consumer main.cpp)
target_link_libraries(proto_consumer PRIVATE protopkg_demo::tests_fixtures_proto_msg)

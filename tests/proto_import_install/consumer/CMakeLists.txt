cmake_minimum_required(VERSION 3.20)
project(protoimp_consumer CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(protoimp_pkg CONFIG REQUIRED)

add_executable(protoimp_consumer main.cpp)
# ext.pb.h imports base.pb.h, so the consumer must depend on both modules.
target_link_libraries(protoimp_consumer PRIVATE
  protoimp_pkg::tests_fixtures_proto_ext
  protoimp_pkg::tests_fixtures_proto_base)
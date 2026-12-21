cmake_minimum_required(VERSION 3.20)
project(real_leveldb_consumer CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(real_leveldb CONFIG REQUIRED)
add_executable(real_leveldb_consumer main.cpp)
target_link_libraries(real_leveldb_consumer PRIVATE
  real_leveldb::third_party_leveldb_api
  real_leveldb::third_party_leveldb_db)

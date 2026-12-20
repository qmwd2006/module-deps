cmake_minimum_required(VERSION 3.20)
project(real_leveldb VERSION 1.0 LANGUAGES CXX)

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
  set(CMAKE_CXX_STANDARD 17)
  set(CMAKE_CXX_STANDARD_REQUIRED ON)
  set(CMAKE_CXX_EXTENSIONS OFF)
  set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
  enable_testing()
endif()

# Shared module_deps from the repo, or installed package.
if(EXISTS "${CMAKE_CURRENT_LIST_DIR}/../../cmake/module_deps.cmake")
  set(_md_cmake_dir "${CMAKE_CURRENT_LIST_DIR}/../../cmake")
else()
  find_package(module_deps CONFIG REQUIRED)
  set(_md_cmake_dir "${MODULE_DEPS_CMAKE_DIR}")
endif()
list(APPEND CMAKE_MODULE_PATH "${_md_cmake_dir}")
include("${_md_cmake_dir}/module_deps_variant.cmake")
include(module_deps)

set(MODULE_DEPS_SOURCE_ROOT "${CMAKE_CURRENT_SOURCE_DIR}" CACHE PATH "" FORCE)
find_package(Threads REQUIRED)

module_deps_layers(
  third_party/leveldb/api
  third_party/leveldb/port
  third_party/leveldb/util
  third_party/leveldb/table
  third_party/leveldb/db
  third_party/leveldb/capi
  third_party/leveldb/memenv
  third_party/leveldb/tools
  code/app
  ft)

# ---------------------------------------------------------------------------
# leveldb modules. Internal headers live in each module's inc/ so upstream
# include paths such as "db/db_impl.h", "table/format.h" keep working.
# ---------------------------------------------------------------------------
module_deps(third_party/leveldb/api)
module_deps(third_party/leveldb/port)

module_deps(third_party/leveldb/util
  third_party/leveldb/api
  third_party/leveldb/port)

module_deps(third_party/leveldb/table
  third_party/leveldb/api
  third_party/leveldb/port
  third_party/leveldb/util)

module_deps(third_party/leveldb/db
  third_party/leveldb/api
  third_party/leveldb/port
  third_party/leveldb/util
  third_party/leveldb/table)

module_deps(third_party/leveldb/capi
  third_party/leveldb/api
  third_party/leveldb/db)

module_deps(third_party/leveldb/memenv
  third_party/leveldb/api
  third_party/leveldb/port
  third_party/leveldb/util)

module_deps(third_party/leveldb/tools
  third_party/leveldb/api
  third_party/leveldb/db)

module_deps(code/app
  third_party/leveldb/api
  third_party/leveldb/db)

# leveldb is intentionally compiled with exceptions/RTTI disabled.
set(_leveldb_lib_modules
  third_party/leveldb/util
  third_party/leveldb/table
  third_party/leveldb/db
  third_party/leveldb/capi
  third_party/leveldb/memenv
  third_party/leveldb/tools)
foreach(_m IN LISTS _leveldb_lib_modules)
  module_deps_options(${_m}
    DEFINITIONS LEVELDB_PLATFORM_POSIX=1 LEVELDB_COMPILE_LIBRARY=1
    COMPILE_OPTIONS -fno-exceptions -fno-rtti)
endforeach()

module_deps_link(third_party/leveldb/db PUBLIC Threads::Threads)
module_deps_link(third_party/leveldb/util PRIVATE Threads::Threads)

# Internal headers are exposed for this P1 example (strict intentionally off).
module_deps_check()

module_deps_export_graph("${CMAKE_BINARY_DIR}/leveldb-module-graph.json")

add_test(NAME leveldb_app COMMAND code_app)
add_subdirectory(ft)

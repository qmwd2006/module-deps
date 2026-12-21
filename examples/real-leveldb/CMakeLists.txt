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
  bench
  ft)

# ---------------------------------------------------------------------------
# leveldb modules. Public API headers are in api/inc. Module-internal headers
# live in port|util|table|memenv/internal and db/private, so upstream include paths
# such as "db/db_impl.h" keep working without exposing them to public consumers.
# ---------------------------------------------------------------------------
module_deps(third_party/leveldb/api)
module_deps(third_party/leveldb/port)

set(_leveldb_port_gen "${CMAKE_CURRENT_BINARY_DIR}/module_deps_gen/leveldb_port")
file(MAKE_DIRECTORY "${_leveldb_port_gen}/port")
set(HAVE_FDATASYNC 1)
set(HAVE_FULLFSYNC 0)
set(HAVE_O_CLOEXEC 1)
set(HAVE_CRC32C 0)
set(HAVE_SNAPPY 0)
set(HAVE_ZSTD 0)
configure_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/third_party/leveldb/port/port_config.h.in"
  "${_leveldb_port_gen}/port/port_config.h" @ONLY)
module_deps_options(third_party/leveldb/port
  INTERNAL_INCLUDE internal
  GENERATED_INCLUDE "${_leveldb_port_gen}")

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

option(MODULE_DEPS_BUILD_BENCH "Build benchmark modules under bench/" OFF)
if(MODULE_DEPS_BUILD_BENCH)
  module_deps(bench/leveldb
    third_party/leveldb/api
    third_party/leveldb/db)
  module_deps_bench(bench/leveldb)
endif()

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

module_deps_options(third_party/leveldb/util INTERNAL_INCLUDE internal)
module_deps_options(third_party/leveldb/table INTERNAL_INCLUDE internal)
module_deps_options(third_party/leveldb/db PRIVATE_INCLUDE private)
module_deps_options(third_party/leveldb/memenv INTERNAL_INCLUDE internal)

module_deps_link(third_party/leveldb/db PUBLIC Threads::Threads)
module_deps_link(third_party/leveldb/util PRIVATE Threads::Threads)

option(MODULE_DEPS_ENABLE_FT "Build functional tests under ft/" ON)
if(MODULE_DEPS_ENABLE_FT)
  add_subdirectory(ft)
endif()

# Public headers are the api/ module only; internals are private/internal.
option(MODULE_DEPS_STRICT_HEADERS
  "Fail if a module's public header includes another module's header" ON)
if(MODULE_DEPS_STRICT_HEADERS)
  module_deps_check(STRICT_PUBLIC_HEADERS)
else()
  module_deps_check()
endif()

module_deps_install(PACKAGE real_leveldb FIND_DEPENDENCIES Threads)

module_deps_export_graph("${CMAKE_BINARY_DIR}/leveldb-module-graph.json")

add_test(NAME leveldb_app COMMAND code_app)
add_test(NAME leveldb_tools_usage COMMAND third_party_leveldb_tools)
set_tests_properties(leveldb_tools_usage PROPERTIES
  PASS_REGULAR_EXPRESSION "Usage: leveldbutil")

if(MODULE_DEPS_BUILD_BENCH)
  add_test(NAME leveldb_bench_smoke
    COMMAND bench_leveldb_bench --benchmark_min_time=0.01s)
  set_tests_properties(leveldb_bench_smoke PROPERTIES
    PASS_REGULAR_EXPRESSION "BM_LevelDB_PutGet")
endif()

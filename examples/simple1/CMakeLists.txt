# Example: simple1 - reusable module graph + functional tests.
# Standalone: cmake -S examples/simple1 -B build
# Framework tests: root CMakeLists.txt adds this directory as a subproject.

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
  cmake_minimum_required(VERSION 3.20)
  project(simple1 VERSION 1.0 LANGUAGES CXX)
  set(CMAKE_CXX_STANDARD 17)
  set(CMAKE_CXX_STANDARD_REQUIRED ON)
  set(CMAKE_CXX_EXTENSIONS OFF)
  set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
  enable_testing()
endif()

# Source-tree use (this repo) or installed package.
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
# Keep example binaries/libraries at the build root (not examples/simple1/...).
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}")
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")

# Layer order (bottom -> top): a module may only depend on the same or a lower layer.
module_deps_layers(code/infra code/libs code/tools code/bin ft)

# -----------------------------------------------------------------------------
# Module dependency graph. Each line defines one module and the exact set of
# modules it may include. Dependency must be named first, dependent after.
# -----------------------------------------------------------------------------
module_deps(code/infra/i1)
module_deps(code/infra/i2)
module_deps(code/infra/log code/infra/i2)
module_deps(code/tools/t1 code/infra/i1)
module_deps(code/tools/t2 code/tools/t1)
module_deps(code/libs/l1  code/infra/i1)
module_deps(code/libs/l2  code/infra/i1 code/libs/l1)
module_deps(code/tools/t3 code/libs/l1 code/libs/l2 code/infra/log)
module_deps(code/bin/b1   code/tools/t1 code/tools/t2)
module_deps(code/bin/b2   code/tools/t3 code/libs/l2 code/infra/i1)

option(MODULE_DEPS_ENABLE_FT "Build functional tests under ft/" ON)
if(MODULE_DEPS_ENABLE_FT)
  add_subdirectory(ft)
endif()

# Configure-time static check: no include may reach a non-declared module.
option(MODULE_DEPS_STRICT_HEADERS
  "Fail if a module's public header includes another module's header" ON)
if(MODULE_DEPS_STRICT_HEADERS)
  message(STATUS "module_deps: enforcing STRICT_PUBLIC_HEADERS (public headers self-contained)")
  module_deps_check(STRICT_PUBLIC_HEADERS)
else()
  module_deps_check()
endif()

# Install + export as package <PROJECT_NAME>.
module_deps_install()

# Emit the declared graph (JSON for tooling, DOT/Mermaid for docs).
module_deps_export_graph("${CMAKE_BINARY_DIR}/module-deps-graph.json")
module_deps_export_graph("${CMAKE_BINARY_DIR}/module-deps-graph.dot" DOT)
module_deps_export_graph("${CMAKE_BINARY_DIR}/module-deps-graph.mmd" MERMAID)

# Actual include edges vs declared deps (audit report).
module_deps_export_includes("${CMAKE_BINARY_DIR}/module-includes.json")

add_test(NAME run_b1 COMMAND code_bin_b1)
set_tests_properties(run_b1 PROPERTIES PASS_REGULAR_EXPRESSION "10 11")

add_test(NAME run_b2 COMMAND code_bin_b2)
set_tests_properties(run_b2 PROPERTIES PASS_REGULAR_EXPRESSION "6 8 OK 13 5")

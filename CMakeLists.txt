cmake_minimum_required(VERSION 3.20)

# Optional ccache: use it as the compiler launcher when available (default ON).
option(MODULE_DEPS_USE_CCACHE "Use ccache for compilation when available" ON)
find_program(CCACHE_PROGRAM ccache)
if(MODULE_DEPS_USE_CCACHE AND CCACHE_PROGRAM AND NOT CMAKE_CXX_COMPILER_LAUNCHER)
  set(CMAKE_C_COMPILER_LAUNCHER   "${CCACHE_PROGRAM}")
  set(CMAKE_CXX_COMPILER_LAUNCHER "${CCACHE_PROGRAM}")
  message(STATUS "module_deps: using ccache (${CCACHE_PROGRAM})")
elseif(MODULE_DEPS_USE_CCACHE AND NOT CCACHE_PROGRAM)
  message(STATUS "module_deps: ccache requested but not found; building without it")
endif()

project(module_deps_example VERSION 1.0 LANGUAGES CXX)

# emit compile_commands.json (used by the Eclipse project generator / clangd)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(module_deps)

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
enable_testing()
if(MODULE_DEPS_ENABLE_FT)
  add_subdirectory(ft)
endif()

# Configure-time static check: no include may reach a non-declared module.
# Strict mode also forbids public headers (inc/) from including any other module.
option(MODULE_DEPS_STRICT_HEADERS
  "Fail if a module's public header includes another module's header" ON)
if(MODULE_DEPS_STRICT_HEADERS)
  message(STATUS "module_deps: enforcing STRICT_PUBLIC_HEADERS (public headers self-contained)")
  module_deps_check(STRICT_PUBLIC_HEADERS)
else()
  module_deps_check()
endif()

# Install + export as package <PROJECT_NAME> (find_package/module_deps_example).
module_deps_install()

# Emit the declared graph (JSON for tooling, DOT/Mermaid for docs).
module_deps_export_graph("${CMAKE_BINARY_DIR}/module-deps-graph.json")
module_deps_export_graph("${CMAKE_BINARY_DIR}/module-deps-graph.dot" DOT)
module_deps_export_graph("${CMAKE_BINARY_DIR}/module-deps-graph.mmd" MERMAID)

# Actual include edges vs declared deps (audit report).
module_deps_export_includes("${CMAKE_BINARY_DIR}/module-includes.json")

# -----------------------------------------------------------------------------
# Tests
# -----------------------------------------------------------------------------
add_test(NAME run_b1 COMMAND code_bin_b1)
set_tests_properties(run_b1 PROPERTIES PASS_REGULAR_EXPRESSION "10 11")

add_test(NAME run_b2 COMMAND code_bin_b2)
set_tests_properties(run_b2 PROPERTIES PASS_REGULAR_EXPRESSION "6 8 OK 13 5")

add_subdirectory(tests)

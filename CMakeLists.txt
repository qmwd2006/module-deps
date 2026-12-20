cmake_minimum_required(VERSION 3.20)

# Optional ccache for framework tests/examples that use module_deps.
option(MODULE_DEPS_USE_CCACHE "Use ccache for compilation when available" ON)
find_program(CCACHE_PROGRAM ccache)
if(MODULE_DEPS_USE_CCACHE AND CCACHE_PROGRAM AND NOT CMAKE_CXX_COMPILER_LAUNCHER)
  set(CMAKE_C_COMPILER_LAUNCHER   "${CCACHE_PROGRAM}")
  set(CMAKE_CXX_COMPILER_LAUNCHER "${CCACHE_PROGRAM}")
  message(STATUS "module_deps: using ccache (${CCACHE_PROGRAM})")
elseif(MODULE_DEPS_USE_CCACHE AND NOT CCACHE_PROGRAM)
  message(STATUS "module_deps: ccache requested but not found")
endif()

project(module_deps_example VERSION 1.2.0 LANGUAGES NONE)

include(CMakePackageConfigHelpers)

# ---------------------------------------------------------------------------
# Install the reusable CMake API and helper scripts as package "module_deps".
# Examples and framework tests are NOT installed.
# ---------------------------------------------------------------------------
install(FILES
  cmake/module_deps.cmake
  cmake/module_deps_variant.cmake
  DESTINATION share/module_deps/cmake)
install(DIRECTORY
  cmake/toolchains
  cmake/variants
  cmake/eclipse
  DESTINATION share/module_deps/cmake)
install(PROGRAMS
  scripts/new_module.sh
  scripts/coverage.sh
  scripts/verify_eclipse_headless.sh
  DESTINATION share/module_deps/scripts)
install(FILES
  scripts/gen_eclipse.cmake
  DESTINATION share/module_deps/scripts)

configure_package_config_file(
  cmake/templates/module_depsConfig.cmake.in
  "${CMAKE_CURRENT_BINARY_DIR}/module_depsConfig.cmake"
  INSTALL_DESTINATION lib/cmake/module_deps)
write_basic_package_version_file(
  "${CMAKE_CURRENT_BINARY_DIR}/module_depsConfigVersion.cmake"
  VERSION "${PROJECT_VERSION}" COMPATIBILITY SameMajorVersion)
install(FILES
  "${CMAKE_CURRENT_BINARY_DIR}/module_depsConfig.cmake"
  "${CMAKE_CURRENT_BINARY_DIR}/module_depsConfigVersion.cmake"
  DESTINATION lib/cmake/module_deps)

# ---------------------------------------------------------------------------
# Optional framework test harness. Examples are independent projects; this is
# only how the reusable library's own regression tests get an example target
# to install/export/graph.
# ---------------------------------------------------------------------------
option(MODULE_DEPS_BUILD_TESTS "Build the module_deps framework regression tests" OFF)
set(MODULE_DEPS_EXAMPLE "simple1" CACHE STRING "Example used by framework tests")

if(MODULE_DEPS_BUILD_TESTS)
  enable_language(CXX)
  set(CMAKE_CXX_STANDARD 17)
  set(CMAKE_CXX_STANDARD_REQUIRED ON)
  set(CMAKE_CXX_EXTENSIONS OFF)
  set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
  include("${CMAKE_CURRENT_SOURCE_DIR}/cmake/module_deps_variant.cmake")
  enable_testing()
  add_subdirectory("examples/${MODULE_DEPS_EXAMPLE}")
  add_subdirectory(tests)
endif()

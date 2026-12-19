cmake_minimum_required(VERSION 3.20)
project(case_positive_headeronly CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# A self-contained header-only module (no deps) stays usable.
module_deps(tests/fixtures/header_only_ok)
module_deps(tests/fixtures/uses_ho tests/fixtures/header_only_ok)

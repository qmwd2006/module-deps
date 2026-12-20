cmake_minimum_required(VERSION 3.20)
project(case_std_standard CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(tests/fixtures/std20)
# Requires C++20 even though the project default is C++17.
module_deps_options(tests/fixtures/std20 STANDARD 20)

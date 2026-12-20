cmake_minimum_required(VERSION 3.20)
project(case_neg_layer CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps_layers(tests/fixtures/lay/low tests/fixtures/lay/high)
# low/a depends on the higher layer -> must fail at configure time.
module_deps(tests/fixtures/lay/low/a tests/fixtures/lay/high)
module_deps(tests/fixtures/lay/high)
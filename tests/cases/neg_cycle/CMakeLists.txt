cmake_minimum_required(VERSION 3.20)
project(case_neg_cycle CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# cyc_a <-> cyc_b is a cycle -> must be rejected at configure time.
module_deps(tests/fixtures/cyc_a tests/fixtures/cyc_b)
module_deps(tests/fixtures/cyc_b tests/fixtures/cyc_a)

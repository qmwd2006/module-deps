cmake_minimum_required(VERSION 3.20)
project(case_positive_i1 CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(code/infra/i1)
# Fixture directly depends on i1 -> including i1/math.hpp is allowed.
module_deps(tests/fixtures/uses_i1_ok code/infra/i1)

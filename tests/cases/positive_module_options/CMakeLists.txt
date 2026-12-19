cmake_minimum_required(VERSION 3.20)
project(case_positive_module_options CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(tests/fixtures/uses_opt)
module_deps_options(tests/fixtures/uses_opt
  DEFINITIONS OPT_MAGIC=9
  INCLUDE_DIRS tests/fixtures/gen_inc)

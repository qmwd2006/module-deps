cmake_minimum_required(VERSION 3.20)
project(case_positive_external_link CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

add_library(ext INTERFACE)
target_compile_definitions(ext INTERFACE EXT_MAGIC=5)

module_deps(tests/fixtures/uses_ext)
module_deps_link(tests/fixtures/uses_ext ext)

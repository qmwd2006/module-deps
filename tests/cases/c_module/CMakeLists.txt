cmake_minimum_required(VERSION 3.20)
project(case_c_module CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
# C modules require the C language to be enabled by the project.
enable_language(C)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(tests/fixtures/cmod)
module_deps(tests/fixtures/cuser tests/fixtures/cmod)

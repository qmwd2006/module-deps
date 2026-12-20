cmake_minimum_required(VERSION 3.20)
project(case_linkopts CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(tests/fixtures/linkopt_app)
module_deps_options(tests/fixtures/linkopt_app
  COMPILE_OPTIONS -DOPT_COMPILE=1
  LINK_OPTIONS -Wl,--no-undefined)

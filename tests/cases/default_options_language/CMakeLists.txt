cmake_minimum_required(VERSION 3.20)
project(case_default_options_language LANGUAGES C CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")
module_deps_default_options(
  CXX_COMPILE_OPTIONS -DCXX_ONLY=1
  C_COMPILE_OPTIONS -DC_ONLY=1)
module_deps(tests/fixtures/default_lang)

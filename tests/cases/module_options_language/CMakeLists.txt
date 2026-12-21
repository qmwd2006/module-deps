cmake_minimum_required(VERSION 3.20)
project(case_module_options_language LANGUAGES C CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")
module_deps(tests/fixtures/default_lang)
module_deps_options(tests/fixtures/default_lang
  CXX_DEFINITIONS CXX_ONLY=1
  C_DEFINITIONS C_ONLY=1)

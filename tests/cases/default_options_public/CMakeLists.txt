cmake_minimum_required(VERSION 3.20)
project(case_default_options_public CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")
module_deps_default_options(
  PUBLIC_DEFINITIONS DEFAULT_PUBLIC_MACRO=7
  INCLUDE tests/fixtures/default_public)
module_deps(tests/fixtures/default_public)
module_deps(tests/fixtures/default_public_app tests/fixtures/default_public)

cmake_minimum_required(VERSION 3.20)
project(case_neg_options_include_dirs CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(tests/fixtures/uses_opt)
# Include roots are fixed by the module graph; INCLUDE_DIRS must be rejected.
module_deps_options(tests/fixtures/uses_opt INCLUDE_DIRS some/dir)

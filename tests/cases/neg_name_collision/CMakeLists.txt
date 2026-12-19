cmake_minimum_required(VERSION 3.20)
project(case_neg_name_collision CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# tests/fixtures/col/a/b_c and tests/fixtures/col/a_b/c both map to target
# tests_fixtures_col_a_b_c -> collision must be reported.
module_deps(tests/fixtures/col/a/b_c)
module_deps(tests/fixtures/col/a_b/c)

cmake_minimum_required(VERSION 3.20)
project(case_neg_sibling_t2 CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)
# Fixture depends on t1 only; t2 is a sibling, not a dependency -> must FAIL.
module_deps(${MODULE_DEPS_REPO_ROOT}/tests/fixtures/uses_t2_from_t1 code/tools/t1)

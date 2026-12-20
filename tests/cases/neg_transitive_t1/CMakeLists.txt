cmake_minimum_required(VERSION 3.20)
project(case_neg_transitive_t1 CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)
module_deps(code/tools/t2 code/tools/t1)
# Fixture depends on t2 only; t1 is t2's private dep -> t1 header must be
# invisible -> must FAIL to build.
module_deps(${MODULE_DEPS_REPO_ROOT}/tests/fixtures/uses_t1_from_t2 code/tools/t2)

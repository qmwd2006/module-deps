cmake_minimum_required(VERSION 3.20)
project(case_neg_header_only_dep CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(code/infra/i1)
# A header-only module declaring a dependency -> module_deps() must reject this
# at configure time (header deps cannot be transitive).
module_deps(${MODULE_DEPS_REPO_ROOT}/tests/fixtures/header_only_with_dep code/infra/i1)

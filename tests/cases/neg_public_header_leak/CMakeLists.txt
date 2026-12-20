cmake_minimum_required(VERSION 3.20)
project(case_neg_public_header_leak CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(code/infra/i1)
# public_leak's public header includes i1; strict mode must reject it.
module_deps(${MODULE_DEPS_REPO_ROOT}/tests/fixtures/public_leak code/infra/i1)
module_deps_check(STRICT_PUBLIC_HEADERS)

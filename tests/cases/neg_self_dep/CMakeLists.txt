cmake_minimum_required(VERSION 3.20)
project(case_neg_self_dep CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# i1 depends on itself -> must be rejected at configure time.
module_deps(code/infra/i1 code/infra/i1)

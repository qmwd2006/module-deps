cmake_minimum_required(VERSION 3.20)
project(case_neg_auto_check CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)
module_deps(code/tools/t2 code/tools/t1)
module_deps(${MODULE_DEPS_REPO_ROOT}/tests/fixtures/rel_bypass code/tools/t2)
# NOTE: no module_deps_check() call here -- the finalize step must run it
# automatically and reject the relative-path include of i1.

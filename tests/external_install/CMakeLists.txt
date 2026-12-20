cmake_minimum_required(VERSION 3.20)
project(extpkg_demo CXX)

if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}/examples/simple1" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

find_package(Threads REQUIRED)

module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)
# Attach an imported external target to a module, then record the package so the
# generated Config.cmake calls find_dependency(Threads) for downstream.
module_deps_link(code/tools/t1 Threads::Threads)
module_deps_install(FIND_DEPENDENCIES Threads)

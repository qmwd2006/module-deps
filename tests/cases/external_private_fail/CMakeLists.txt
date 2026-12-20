cmake_minimum_required(VERSION 3.20)
project(case_external_private_fail CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

add_library(ext_iface INTERFACE)
target_include_directories(ext_iface INTERFACE "${MODULE_DEPS_REPO_ROOT}/tests/fixtures/ext_iface/inc")

module_deps(tests/fixtures/pub_ext)
# PRIVATE: consumer can't see ext_iface -> its compile of pub_ext/pub.hpp fails.
module_deps_link(tests/fixtures/pub_ext PRIVATE ext_iface)
module_deps(tests/fixtures/pub_ext_user tests/fixtures/pub_ext)

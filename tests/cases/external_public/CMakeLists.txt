cmake_minimum_required(VERSION 3.20)
project(case_external_public CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

add_library(ext_iface INTERFACE)
target_include_directories(ext_iface INTERFACE "${MODULE_DEPS_REPO_ROOT}/tests/fixtures/ext_iface/inc")

module_deps(tests/fixtures/pub_ext)
# PUBLIC: ext_iface's includes propagate so consumers of pub_ext can compile its
# public header that includes <ext/ext.hpp>.
module_deps_link(tests/fixtures/pub_ext PUBLIC ext_iface)
module_deps(tests/fixtures/pub_ext_user tests/fixtures/pub_ext)

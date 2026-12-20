cmake_minimum_required(VERSION 3.20)
project(case_neg_proto_import_transitive CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

module_deps(tests/fixtures/proto_base)
module_deps(tests/fixtures/proto_ext tests/fixtures/proto_base)
# Only proto_ext: base.pb.h (included by ext.pb.h) must not be visible.
module_deps(tests/fixtures/proto_ext_leak tests/fixtures/proto_ext)

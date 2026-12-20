cmake_minimum_required(VERSION 3.20)
project(case_protobuf_import CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# base module owns base.proto; ext imports it across modules.
module_deps(tests/fixtures/proto_base)
module_deps(tests/fixtures/proto_ext tests/fixtures/proto_base)
module_deps(tests/fixtures/proto_ext_user tests/fixtures/proto_ext tests/fixtures/proto_base)
module_deps(tests/fixtures/proto_ext_app tests/fixtures/proto_ext tests/fixtures/proto_base)

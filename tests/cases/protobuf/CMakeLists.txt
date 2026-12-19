cmake_minimum_required(VERSION 3.20)
project(case_protobuf CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# proto-only module: generated .pb.cc compiled into a static lib
module_deps(tests/fixtures/proto_only)
# module with inc + src + proto; exposes generated msg.pb.h publicly
module_deps(tests/fixtures/proto_msg)
# consumer module using proto_msg's generated header + protobuf include path
module_deps(tests/fixtures/proto_user tests/fixtures/proto_msg)
# executable that generates, links and runs against protobuf (exercises linking)
module_deps(tests/fixtures/proto_app tests/fixtures/proto_msg)

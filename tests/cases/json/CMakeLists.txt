cmake_minimum_required(VERSION 3.20)
project(case_json CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

# Third-party single-header JSON library as a header-only module.
module_deps(examples/simple1/code/third_party/json)
# Consumer library module using nlohmann::json.
module_deps(tests/fixtures/json_user examples/simple1/code/third_party/json)
# Executable using nlohmann::json.
module_deps(tests/fixtures/json_app examples/simple1/code/third_party/json)

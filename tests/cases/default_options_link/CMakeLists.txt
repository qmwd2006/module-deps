cmake_minimum_required(VERSION 3.20)
project(case_default_options_link CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_REPO_ROOT}" CACHE PATH "" FORCE)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")
set(extra_dir "${CMAKE_CURRENT_BINARY_DIR}/extra")
file(MAKE_DIRECTORY "${extra_dir}")
file(WRITE "${extra_dir}/extra.cpp" "extern \"C\" int extra_value() { return 0; }\n")
add_library(extra STATIC "${extra_dir}/extra.cpp")
set_target_properties(extra PROPERTIES ARCHIVE_OUTPUT_DIRECTORY "${extra_dir}")
module_deps_default_options(
  LINK_DIRS "${extra_dir}"
  LINK_LIBRARIES -lextra
  LINK_OPTIONS -Wl,--no-undefined)
module_deps(tests/fixtures/default_link_app)

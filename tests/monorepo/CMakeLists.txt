cmake_minimum_required(VERSION 3.20)
project(mono CXX)
if(NOT DEFINED MODULE_DEPS_REPO_ROOT)
  message(FATAL_ERROR "MODULE_DEPS_REPO_ROOT is required")
endif()
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include("${MODULE_DEPS_REPO_ROOT}/cmake/module_deps.cmake")

add_subdirectory(alpha)
add_subdirectory(beta)

# Combined export across both namespaces (no NAMESPACE filter).
module_deps_export_graph("${CMAKE_BINARY_DIR}/all-graph.json")
module_deps_export_graph("${CMAKE_BINARY_DIR}/all-graph.mmd" MERMAID)
module_deps_export_includes("${CMAKE_BINARY_DIR}/all-includes.json")

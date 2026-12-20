# Unit checks for module_deps helper functions (run in script mode).
if(NOT DEFINED ROOT)
  message(FATAL_ERROR "unit_helpers.cmake: ROOT required")
endif()
include("${ROOT}/cmake/module_deps.cmake")

# default namespace: sanitized target name
set(MODULE_DEPS_NAMESPACE "")
_module_deps_plain_target(_t1 "code/tools/t1")
if(NOT _t1 STREQUAL "code_tools_t1")
  message(FATAL_ERROR "default target name = '${_t1}'")
endif()
_module_deps_target_lookup(_lt1 "code/tools/t1")
if(NOT _lt1 STREQUAL "code_tools_t1")
  message(FATAL_ERROR "lookup fallback = '${_lt1}'")
endif()

# namespaced target name uses <ns>__ prefix
set(MODULE_DEPS_NAMESPACE "alpha")
_module_deps_plain_target(_t2 "util")
if(NOT _t2 STREQUAL "alpha__util")
  message(FATAL_ERROR "namespaced target name = '${_t2}'")
endif()

# namespace key sanitization
_module_deps_ns_key(_k1 "")
if(NOT _k1 STREQUAL "DEFAULT")
  message(FATAL_ERROR "default ns key = '${_k1}'")
endif()
_module_deps_ns_key(_k2 "a.b-c")
if(NOT _k2 STREQUAL "a_b_c")
  message(FATAL_ERROR "sanitized ns key = '${_k2}'")
endif()

message(STATUS "OK: helper unit checks passed")
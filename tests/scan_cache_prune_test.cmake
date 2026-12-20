# Verify the scan cache prunes entries for files that no longer exist.
if(NOT DEFINED BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "scan_cache_prune_test.cmake: BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BIN}")
set(_proj "${BIN}/proj")
set(_build "${BIN}/build")
file(MAKE_DIRECTORY "${_proj}/mod/inc/x")

set(_cml "cmake_minimum_required(VERSION 3.20)\nproject(p CXX)\nset(CMAKE_CXX_STANDARD 17)\nset(MODULE_DEPS_SOURCE_ROOT \"\${CMAKE_CURRENT_SOURCE_DIR}\" CACHE PATH \"\" FORCE)\ninclude(\"${ROOT}/cmake/module_deps.cmake\")\nmodule_deps(mod)\nmodule_deps_check()\n")
file(WRITE "${_proj}/CMakeLists.txt" "${_cml}")
set(_hdr "${_proj}/mod/inc/x/x.h")
file(WRITE "${_hdr}" "#pragma once\n#include <string>\n")

execute_process(COMMAND ${CMAKE_COMMAND} -S "${_proj}" -B "${_build}"
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "first configure failed:\n${o0}\n${e0}")
endif()
set(_cache "${_build}/module_deps_scan_cache.txt")
if(NOT EXISTS "${_cache}")
  message(FATAL_ERROR "cache file missing")
endif()
file(READ "${_cache}" _c0)
string(FIND "${_c0}" "${_hdr}" _p0)
if(_p0 EQUAL -1)
  message(FATAL_ERROR "cache does not contain scanned header:\n${_c0}")
endif()

# Delete the header and reconfigure: its cache entry must be pruned.
file(REMOVE "${_hdr}")
execute_process(COMMAND ${CMAKE_COMMAND} -S "${_proj}" -B "${_build}"
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "second configure failed:\n${o1}\n${e1}")
endif()
file(READ "${_cache}" _c1)
string(FIND "${_c1}" "${_hdr}" _p1)
if(NOT _p1 EQUAL -1)
  message(FATAL_ERROR "cache still contains deleted file:\n${_c1}")
endif()
message(STATUS "OK: scan cache pruned deleted file entry")
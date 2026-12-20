# Verify the persistent include-scan cache: a second configure in the same build
# dir must report cache hits (files unchanged) and still succeed.
if(NOT DEFINED SRC OR NOT DEFINED BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "scan_cache_test.cmake: SRC, BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BIN}")

execute_process(COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "first configure failed:\n${o0}\n${e0}")
endif()
if(NOT EXISTS "${BIN}/module_deps_scan_cache.txt")
  message(FATAL_ERROR "scan cache file was not written")
endif()

execute_process(COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "second configure failed:\n${o1}\n${e1}")
endif()

set(_all "${o1}${e1}")
if(NOT _all MATCHES "include scan cache: ([0-9]+) hits")
  message(FATAL_ERROR "no cache stats in second configure:\n${_all}")
endif()
if(CMAKE_MATCH_1 LESS 1)
  message(FATAL_ERROR "expected cache hits > 0 on second configure, got ${CMAKE_MATCH_1}")
endif()
message(STATUS "OK: scan cache reused (${CMAKE_MATCH_1} hits on second configure)")
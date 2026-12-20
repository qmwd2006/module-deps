# A computed #include (via macro) cannot be analyzed; the check must emit a
# warning (not silently ignore it) and configuration must still succeed.
if(NOT DEFINED SRC OR NOT DEFINED BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "computed_include_test.cmake: SRC, BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BIN}")
execute_process(COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "configure failed:\n${o0}\n${e0}")
endif()
set(_all "${o0}${e0}")
string(FIND "${_all}" "cannot analyze computed #include" _p)
if(_p EQUAL -1)
  message(FATAL_ERROR "expected computed-include warning, got:\n${_all}")
endif()
message(STATUS "OK: computed include produced a warning")
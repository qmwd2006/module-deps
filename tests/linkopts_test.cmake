# Verify module_deps_options(LINK_OPTIONS ...) actually reaches the link step.
if(NOT DEFINED SRC OR NOT DEFINED BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "linkopts_test.cmake: SRC, BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BIN}")

execute_process(
  COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "configure failed:\n${o0}\n${e0}")
endif()

execute_process(
  COMMAND ${CMAKE_COMMAND} --build "${BIN}"
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "build failed:\n${o1}\n${e1}")
endif()

file(GLOB _link_txt "${BIN}/CMakeFiles/*.dir/link.txt")
if(NOT _link_txt)
  message(FATAL_ERROR "link.txt not found under ${BIN}")
endif()
file(READ "${_link_txt}" _link)
string(FIND "${_link}" "--no-undefined" _pos)
if(_pos EQUAL -1)
  message(FATAL_ERROR "LINK_OPTIONS not applied; link command was:\n${_link}")
endif()

execute_process(COMMAND "${BIN}/tests_fixtures_linkopt_app" RESULT_VARIABLE r2)
if(NOT r2 EQUAL 0)
  message(FATAL_ERROR "executable returned ${r2}")
endif()

message(STATUS "OK: LINK_OPTIONS (-Wl,--no-undefined) applied and binary ran")

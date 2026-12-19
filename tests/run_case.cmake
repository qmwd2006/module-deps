# Driver for a single test case.
# Inputs: -DSRC -DBIN -DROOT -DEXPECT {PASS|BUILD_FAIL|CONFIG_FAIL} [-DMATCH=<substr>]
if(NOT DEFINED SRC OR NOT DEFINED BIN OR NOT DEFINED ROOT OR NOT DEFINED EXPECT)
  message(FATAL_ERROR "run_case.cmake: SRC, BIN, ROOT and EXPECT are required")
endif()
if(NOT DEFINED MATCH)
  set(MATCH "")
endif()

file(REMOVE_RECURSE "${BIN}")

execute_process(
  COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE cfg_result
  OUTPUT_VARIABLE cfg_stdout
  ERROR_VARIABLE  cfg_stderr)

if(EXPECT STREQUAL "CONFIG_FAIL")
  if(cfg_result EQUAL 0)
    message(FATAL_ERROR "expected configure to FAIL but it succeeded: ${SRC}")
  endif()
  if(NOT MATCH STREQUAL "")
    string(FIND "${cfg_stdout}${cfg_stderr}" "${MATCH}" _m)
    if(_m EQUAL -1)
      message(FATAL_ERROR "configure failed but message did not contain '${MATCH}':\n${cfg_stdout}\n${cfg_stderr}")
    endif()
  endif()
  message(STATUS "OK: configure failed as expected: ${SRC}")
  return()
endif()

if(NOT cfg_result EQUAL 0)
  message(FATAL_ERROR "configure failed for ${SRC}\n${cfg_stdout}\n${cfg_stderr}")
endif()

execute_process(
  COMMAND ${CMAKE_COMMAND} --build "${BIN}"
  RESULT_VARIABLE build_result
  OUTPUT_VARIABLE build_stdout
  ERROR_VARIABLE  build_stderr)

if(EXPECT STREQUAL "BUILD_FAIL")
  if(build_result EQUAL 0)
    message(FATAL_ERROR "expected build to FAIL but it succeeded: ${SRC}")
  endif()
  if(NOT MATCH STREQUAL "")
    string(FIND "${build_stdout}${build_stderr}" "${MATCH}" _m)
    if(_m EQUAL -1)
      message(FATAL_ERROR "build failed but output did not contain '${MATCH}':\n${build_stdout}\n${build_stderr}")
    endif()
  endif()
  message(STATUS "OK: build failed as expected: ${SRC}")
elseif(EXPECT STREQUAL "PASS")
  if(NOT build_result EQUAL 0)
    message(FATAL_ERROR "build failed: ${SRC}\n${build_stdout}\n${build_stderr}")
  endif()
  message(STATUS "OK: build succeeded: ${SRC}")
else()
  message(FATAL_ERROR "run_case.cmake: unknown EXPECT='${EXPECT}'")
endif()

# Verify module_deps_options(... UNITY ON) actually enables CMake unity build.
if(NOT DEFINED SRC OR NOT DEFINED BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "unity_test.cmake: SRC, BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BIN}")

execute_process(
  COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}"
          "-DMODULE_DEPS_REPO_ROOT=${ROOT}" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "configure failed:\n${o0}\n${e0}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --build "${BIN}"
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "build failed:\n${o1}\n${e1}")
endif()

file(READ "${BIN}/compile_commands.json" _cc)
string(FIND "${_cc}" "unity_0_cxx" _p1)
string(FIND "${_cc}" "Unity/unity" _p2)
if(_p1 EQUAL -1 AND _p2 EQUAL -1)
  file(GLOB_RECURSE _ufiles "${BIN}/*unity_*")
  if(NOT _ufiles)
    message(FATAL_ERROR "no unity build artifacts found")
  endif()
endif()
message(STATUS "OK: unity build enabled")
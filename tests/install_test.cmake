# End-to-end install/export test.
# Inputs: -DBUILD_DIR -DPREFIX -DCONSUMER_SRC -DCONSUMER_BIN
if(NOT DEFINED BUILD_DIR OR NOT DEFINED PREFIX OR NOT DEFINED CONSUMER_SRC OR NOT DEFINED CONSUMER_BIN)
  message(FATAL_ERROR "install_test.cmake: BUILD_DIR, PREFIX, CONSUMER_SRC, CONSUMER_BIN required")
endif()

file(REMOVE_RECURSE "${PREFIX}" "${CONSUMER_BIN}")

# 1) install the already-built project into a throwaway prefix
execute_process(
  COMMAND ${CMAKE_COMMAND} --install "${BUILD_DIR}" --prefix "${PREFIX}"
  RESULT_VARIABLE r_out OUTPUT_VARIABLE r_stdout ERROR_VARIABLE r_stderr)
if(NOT r_out EQUAL 0)
  message(FATAL_ERROR "install failed:\n${r_stdout}\n${r_stderr}")
endif()

# 2) configure the consumer via find_package against the prefix
execute_process(
  COMMAND ${CMAKE_COMMAND} -S "${CONSUMER_SRC}" -B "${CONSUMER_BIN}"
          "-DCMAKE_PREFIX_PATH=${PREFIX}"
  RESULT_VARIABLE c_out OUTPUT_VARIABLE c_stdout ERROR_VARIABLE c_stderr)
if(NOT c_out EQUAL 0)
  message(FATAL_ERROR "consumer configure failed:\n${c_stdout}\n${c_stderr}")
endif()

# 3) build and run it
execute_process(
  COMMAND ${CMAKE_COMMAND} --build "${CONSUMER_BIN}"
  RESULT_VARIABLE b_out OUTPUT_VARIABLE b_stdout ERROR_VARIABLE b_stderr)
if(NOT b_out EQUAL 0)
  message(FATAL_ERROR "consumer build failed:\n${b_stdout}\n${b_stderr}")
endif()

execute_process(
  COMMAND "${CONSUMER_BIN}/consumer"
  RESULT_VARIABLE run_out OUTPUT_VARIABLE run_stdout ERROR_VARIABLE run_stderr)
if(NOT run_out EQUAL 0)
  message(FATAL_ERROR "consumer run failed:\n${run_stdout}\n${run_stderr}")
endif()
string(STRIP "${run_stdout}" run_stdout)
if(NOT run_stdout STREQUAL "11")
  message(FATAL_ERROR "consumer output was '${run_stdout}', expected '11'")
endif()
message(STATUS "OK: install/export round-trip produced '11'")

# 4) negative: a consumer linking only t2 must NOT see i1's headers after install
set(_bad_src "${CONSUMER_SRC}/../consumer_bad")
set(_bad_bin "${CONSUMER_BIN}-bad")
file(REMOVE_RECURSE "${_bad_bin}")
execute_process(
  COMMAND ${CMAKE_COMMAND} -S "${_bad_src}" -B "${_bad_bin}" "-DCMAKE_PREFIX_PATH=${PREFIX}"
  RESULT_VARIABLE bc_out OUTPUT_VARIABLE bc_stdout ERROR_VARIABLE bc_stderr)
if(NOT bc_out EQUAL 0)
  message(FATAL_ERROR "bad-consumer configure failed:\n${bc_stdout}\n${bc_stderr}")
endif()
execute_process(
  COMMAND ${CMAKE_COMMAND} --build "${_bad_bin}"
  RESULT_VARIABLE bb_out OUTPUT_VARIABLE bb_stdout ERROR_VARIABLE bb_stderr)
if(bb_out EQUAL 0)
  message(FATAL_ERROR "bad consumer built successfully but i1 should be invisible after install")
endif()
string(FIND "${bb_stdout}${bb_stderr}" "No such file" _nf)
if(_nf EQUAL -1)
  message(FATAL_ERROR "bad consumer failed but not due to a missing header:\n${bb_stdout}\n${bb_stderr}")
endif()
message(STATUS "OK: installed package preserves non-transitive include isolation")


# Install the reusable package, then configure/build a consumer that only uses
# find_package(module_deps CONFIG).
if(NOT DEFINED PREFIX OR NOT DEFINED SRC OR NOT DEFINED BIN)
  message(FATAL_ERROR "package_consumer_test.cmake: PREFIX, SRC, BIN required")
endif()
file(REMOVE_RECURSE "${BIN}")

execute_process(
  COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BIN}"
          "-DCMAKE_PREFIX_PATH=${PREFIX}"
  RESULT_VARIABLE cfg OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT cfg EQUAL 0)
  message(FATAL_ERROR "consumer configure failed:\n${out}\n${err}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --build "${BIN}" -j 4
  RESULT_VARIABLE build OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT build EQUAL 0)
  message(FATAL_ERROR "consumer build failed:\n${out}\n${err}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} -E chdir "${BIN}" ctest --output-on-failure
  RESULT_VARIABLE test OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT test EQUAL 0)
  message(FATAL_ERROR "consumer ctest failed:\n${out}\n${err}")
endif()
message(STATUS "OK: find_package(module_deps) consumer built and ran")

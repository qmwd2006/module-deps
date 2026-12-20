# End-to-end: install a protobuf-backed package and consume it via find_package.
# Verifies generated headers are installed, the exported protobuf dependency is
# found (correct package name + CONFIG), and downstream links (abseil deps).
if(NOT DEFINED SRC OR NOT DEFINED BUILD_DIR OR NOT DEFINED PREFIX OR NOT DEFINED CONSUMER_SRC OR NOT DEFINED CONSUMER_BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "proto_install_test.cmake: SRC, BUILD_DIR, PREFIX, CONSUMER_SRC, CONSUMER_BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BUILD_DIR}" "${PREFIX}" "${CONSUMER_BIN}")

execute_process(COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BUILD_DIR}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "project configure failed:\n${o0}\n${e0}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --build "${BUILD_DIR}"
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "project build failed:\n${o1}\n${e1}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --install "${BUILD_DIR}" --prefix "${PREFIX}"
  RESULT_VARIABLE r2 OUTPUT_VARIABLE o2 ERROR_VARIABLE e2)
if(NOT r2 EQUAL 0)
  message(FATAL_ERROR "install failed:\n${o2}\n${e2}")
endif()

execute_process(COMMAND ${CMAKE_COMMAND} -S "${CONSUMER_SRC}" -B "${CONSUMER_BIN}" "-DCMAKE_PREFIX_PATH=${PREFIX}"
  RESULT_VARIABLE r3 OUTPUT_VARIABLE o3 ERROR_VARIABLE e3)
if(NOT r3 EQUAL 0)
  message(FATAL_ERROR "consumer configure failed (protobuf find_dependency?):\n${o3}\n${e3}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --build "${CONSUMER_BIN}"
  RESULT_VARIABLE r4 OUTPUT_VARIABLE o4 ERROR_VARIABLE e4)
if(NOT r4 EQUAL 0)
  message(FATAL_ERROR "consumer build failed:\n${o4}\n${e4}")
endif()
execute_process(COMMAND "${CONSUMER_BIN}/proto_consumer"
  RESULT_VARIABLE r5 OUTPUT_VARIABLE o5 ERROR_VARIABLE e5)
if(NOT r5 EQUAL 0)
  message(FATAL_ERROR "consumer run failed:\n${o5}\n${e5}")
endif()
string(STRIP "${o5}" o5)
if(NOT o5 STREQUAL "4")
  message(FATAL_ERROR "consumer output '${o5}', expected '4'")
endif()
message(STATUS "OK: protobuf package install/consume round-trip produced '4'")

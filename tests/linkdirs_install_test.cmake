# Verify LINK_DIRS does not leak absolute build paths into the installed export.
if(NOT DEFINED SRC OR NOT DEFINED BUILD_DIR OR NOT DEFINED PREFIX OR NOT DEFINED ROOT)
  message(FATAL_ERROR "linkdirs_install_test.cmake: SRC, BUILD_DIR, PREFIX, ROOT required")
endif()

file(REMOVE_RECURSE "${BUILD_DIR}" "${PREFIX}")

execute_process(COMMAND ${CMAKE_COMMAND} -S "${SRC}" -B "${BUILD_DIR}" "-DMODULE_DEPS_REPO_ROOT=${ROOT}"
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "configure failed:\n${o0}\n${e0}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --build "${BUILD_DIR}"
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "build failed:\n${o1}\n${e1}")
endif()
execute_process(COMMAND ${CMAKE_COMMAND} --install "${BUILD_DIR}" --prefix "${PREFIX}"
  RESULT_VARIABLE r2 OUTPUT_VARIABLE o2 ERROR_VARIABLE e2)
if(NOT r2 EQUAL 0)
  message(FATAL_ERROR "install failed:\n${o2}\n${e2}")
endif()

set(_targets "${PREFIX}/lib/cmake/linkdirs_pkg/linkdirs_pkgTargets.cmake")
if(NOT EXISTS "${_targets}")
  message(FATAL_ERROR "exported targets file not found: ${_targets}")
endif()
file(READ "${_targets}" _content)

# The absolute link directory from the source tree must NOT appear in the export.
string(FIND "${_content}" "${ROOT}/tests/fixtures/linkdir" _pos)
if(NOT _pos EQUAL -1)
  message(FATAL_ERROR "absolute LINK_DIRS path leaked into exported package:\n${_content}")
endif()

message(STATUS "OK: LINK_DIRS is build-interface only; not present in installed export")

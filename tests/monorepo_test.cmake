# Monorepo namespace isolation: two components with identical module paths
# (util, app) but different roots/namespaces must coexist and build independently.
if(NOT DEFINED SRC OR NOT DEFINED BUILD_DIR OR NOT DEFINED PREFIX OR NOT DEFINED ROOT)
  message(FATAL_ERROR "monorepo_test.cmake: SRC, BUILD_DIR, PREFIX, ROOT required")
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

# Both executables exist under namespaced target names and run correctly.
foreach(_case "alpha|alpha:1" "beta|beta:2")
  string(REPLACE "|" ";" _p "${_case}")
  list(GET _p 0 _ns)
  list(GET _p 1 _want)
  set(_exe "${BUILD_DIR}/${_ns}/${_ns}__app")
  if(NOT EXISTS "${_exe}")
    message(FATAL_ERROR "expected namespaced executable ${_exe}")
  endif()
  execute_process(COMMAND "${_exe}" RESULT_VARIABLE rr OUTPUT_VARIABLE rrout ERROR_VARIABLE rrerr)
  if(NOT rr EQUAL 0)
    message(FATAL_ERROR "${_ns} app failed: ${rrout} ${rrerr}")
  endif()
  string(STRIP "${rrout}" rrout)
  if(NOT rrout STREQUAL "${_want}")
    message(FATAL_ERROR "${_ns} app output '${rrout}', expected '${_want}'")
  endif()
endforeach()

# Each component installs its own package.
execute_process(COMMAND ${CMAKE_COMMAND} --install "${BUILD_DIR}" --prefix "${PREFIX}"
  RESULT_VARIABLE r2 OUTPUT_VARIABLE o2 ERROR_VARIABLE e2)
if(NOT r2 EQUAL 0)
  message(FATAL_ERROR "install failed:\n${o2}\n${e2}")
endif()
foreach(_pkg alpha_pkg beta_pkg)
  if(NOT EXISTS "${PREFIX}/lib/cmake/${_pkg}/${_pkg}Config.cmake")
    message(FATAL_ERROR "missing package config for ${_pkg}")
  endif()
endforeach()

# Each package is consumed independently via find_package.
foreach(_c consumer_alpha consumer_beta)
  set(_csrc "${SRC}/${_c}")
  set(_cbin "${BUILD_DIR}/${_c}-build")
  execute_process(COMMAND ${CMAKE_COMMAND} -S "${_csrc}" -B "${_cbin}" "-DCMAKE_PREFIX_PATH=${PREFIX}"
    RESULT_VARIABLE _cr0 OUTPUT_VARIABLE _co0 ERROR_VARIABLE _ce0)
  if(NOT _cr0 EQUAL 0)
    message(FATAL_ERROR "${_c} configure failed:\n${_co0}\n${_ce0}")
  endif()
  execute_process(COMMAND ${CMAKE_COMMAND} --build "${_cbin}"
    RESULT_VARIABLE _cr1 OUTPUT_VARIABLE _co1 ERROR_VARIABLE _ce1)
  if(NOT _cr1 EQUAL 0)
    message(FATAL_ERROR "${_c} build failed:\n${_co1}\n${_ce1}")
  endif()
  execute_process(COMMAND "${_cbin}/${_c}"
    RESULT_VARIABLE _cr2 OUTPUT_VARIABLE _co2 ERROR_VARIABLE _ce2)
  if(NOT _cr2 EQUAL 0)
    message(FATAL_ERROR "${_c} run failed:\n${_co2}\n${_ce2}")
  endif()
  string(STRIP "${_co2}" _co2)
  if(_c STREQUAL "consumer_alpha")
    set(_want "1")
  else()
    set(_want "2")
  endif()
  if(NOT _co2 STREQUAL _want)
    message(FATAL_ERROR "${_c} output '${_co2}', expected '${_want}'")
  endif()
endforeach()
message(STATUS "OK: both monorepo packages consumed independently")

message(STATUS "OK: monorepo namespaces isolated (alpha:1, beta:2; separate packages)")

# Combined graph export (no NAMESPACE) must include both namespaces.
file(READ "${BUILD_DIR}/all-graph.json" _gj)
foreach(_ns alpha beta)
  string(FIND "${_gj}" "\"namespace\": \"${_ns}\"" _p1)
  if(_p1 EQUAL -1)
    message(FATAL_ERROR "combined graph missing namespace ${_ns}:\n${_gj}")
  endif()
endforeach()
file(READ "${BUILD_DIR}/all-graph.mmd" _gm)
string(FIND "${_gm}" "alpha::util" _p2)
string(FIND "${_gm}" "beta::util" _p3)
if(_p2 EQUAL -1 OR _p3 EQUAL -1)
  message(FATAL_ERROR "combined mermaid missing namespaced nodes:\n${_gm}")
endif()
message(STATUS "OK: combined graph export covers both namespaces")

file(READ "${BUILD_DIR}/all-includes.json" _ij)
foreach(_ns alpha beta)
  string(FIND "${_ij}" "\"namespace\": \"${_ns}\"" _q)
  if(_q EQUAL -1)
    message(FATAL_ERROR "combined include report missing namespace ${_ns}:\n${_ij}")
  endif()
endforeach()
message(STATUS "OK: combined include report covers both namespaces")

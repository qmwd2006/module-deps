# Generate an Eclipse project from the main build's compile_commands.json and
# run V1 (structure) + V2 (flag fidelity) checks.
if(NOT DEFINED ROOT OR NOT DEFINED SOURCE_DIR OR NOT DEFINED BUILD_DIR OR NOT DEFINED BIN)
  message(FATAL_ERROR "eclipse_project_test.cmake: ROOT, SOURCE_DIR, BUILD_DIR, BIN required")
endif()
if(NOT DEFINED NAME)
  set(NAME "simple1")
endif()

file(REMOVE_RECURSE "${BIN}")
file(MAKE_DIRECTORY "${BIN}")
set(_proj "${BIN}/project")

execute_process(
  COMMAND ${CMAKE_COMMAND}
    "-DSOURCE_DIR=${SOURCE_DIR}"
    "-DBUILD_DIR=${BUILD_DIR}"
    "-DPROJECT_DIR=${_proj}"
    "-DNAME=${NAME}"
    "-DCXX=${CXX}"
    -DFORCE=1
    -P "${ROOT}/scripts/gen_eclipse.cmake"
  RESULT_VARIABLE _r OUTPUT_VARIABLE _out ERROR_VARIABLE _err)
if(NOT _r EQUAL 0)
  message(FATAL_ERROR "gen_eclipse.cmake failed:\n${_out}\n${_err}")
endif()

foreach(_f ".project" ".cproject" ".settings/org.eclipse.cdt.core.prefs")
  if(NOT EXISTS "${_proj}/${_f}")
    message(FATAL_ERROR "missing generated file: ${_f}")
  endif()
endforeach()

find_program(_py python3)
if(NOT _py)
  message(FATAL_ERROR "eclipse_project_test: python3 is required for V1/V2 checks")
endif()
execute_process(
  COMMAND "${_py}" "${ROOT}/tests/check_eclipse_project.py"
          --project-dir "${_proj}"
          --source-dir "${SOURCE_DIR}"
          --build-dir "${BUILD_DIR}"
          --compile-db "${BUILD_DIR}/compile_commands.json"
          --name "${NAME}"
  RESULT_VARIABLE _vr OUTPUT_VARIABLE _vo ERROR_VARIABLE _ve)
if(NOT _vr EQUAL 0)
  message(FATAL_ERROR "V1/V2 checks failed:\n${_vo}\n${_ve}")
endif()
message(STATUS "${_vo}")
message(STATUS "OK: Eclipse project V1/V2 checks passed")

# Verify Eclipse project generation when the project lives at ft/ or below it.
# Requires ROOT, SOURCE_DIR, BUILD_DIR, BIN, NAME, CXX.
if(NOT DEFINED ROOT OR NOT DEFINED SOURCE_DIR OR NOT DEFINED BUILD_DIR OR
   NOT DEFINED BIN OR NOT DEFINED NAME OR NOT DEFINED CXX)
  message(FATAL_ERROR "eclipse_project_descendant_test.cmake: ROOT/SOURCE_DIR/BUILD_DIR/BIN/NAME/CXX required")
endif()

file(MAKE_DIRECTORY "${BIN}")
set(_gen "${ROOT}/scripts/gen_eclipse.cmake")
set(_check "${ROOT}/tests/check_eclipse_project.py")
set(_py python3)
set(_ft "${SOURCE_DIR}/ft")
if(NOT IS_DIRECTORY "${_ft}")
  message(FATAL_ERROR "source has no ft/ directory: ${_ft}")
endif()

function(run_case project_dir)
  message(STATUS "== Eclipse descendant case: ${project_dir}")
  execute_process(
    COMMAND ${CMAKE_COMMAND}
      "-DSOURCE_DIR=${SOURCE_DIR}"
      "-DBUILD_DIR=${BUILD_DIR}"
      "-DPROJECT_DIR=${project_dir}"
      "-DNAME=${NAME}"
      "-DCXX=${CXX}"
      "-DCC=cc"
      -DFORCE=1
      -P "${_gen}"
    RESULT_VARIABLE _r OUTPUT_VARIABLE _out ERROR_VARIABLE _err)
  if(NOT _r EQUAL 0)
    message(FATAL_ERROR "gen_eclipse failed for ${project_dir}:\n${_out}\n${_err}")
  endif()
  execute_process(
    COMMAND "${_py}" "${_check}"
      --project-dir "${project_dir}"
      --source-dir "${SOURCE_DIR}"
      --build-dir "${BUILD_DIR}"
      --compile-db "${BUILD_DIR}/compile_commands.json"
      --name "${NAME}"
    RESULT_VARIABLE _vr OUTPUT_VARIABLE _vo ERROR_VARIABLE _ve)
  if(NOT _vr EQUAL 0)
    message(FATAL_ERROR "Eclipse checks failed for ${project_dir}:\n${_vo}\n${_ve}")
  endif()
  message(STATUS "${_vo}")
endfunction()

# Nested project: SOURCE_DIR/ft/eclipse-descendant-test
set(_nested "${_ft}/eclipse-descendant-test")
file(REMOVE_RECURSE "${_nested}")
run_case("${_nested}")
file(REMOVE_RECURSE "${_nested}")

# Exact top-level source dir project: SOURCE_DIR/ft
# It is generated temporarily and cleaned up immediately after validation.
set(_exact "${_ft}")
file(REMOVE_RECURSE "${_exact}/.project")
file(REMOVE_RECURSE "${_exact}/.cproject")
file(REMOVE_RECURSE "${_exact}/.settings")
run_case("${_exact}")
file(REMOVE_RECURSE "${_exact}/.project")
file(REMOVE_RECURSE "${_exact}/.cproject")
file(REMOVE_RECURSE "${_exact}/.settings")

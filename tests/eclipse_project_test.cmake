# Generate an Eclipse project from the main build's compile_commands.json and
# verify the tree links and index flags.
if(NOT DEFINED ROOT OR NOT DEFINED SOURCE_DIR OR NOT DEFINED BUILD_DIR OR NOT DEFINED BIN)
  message(FATAL_ERROR "eclipse_project_test.cmake: ROOT, SOURCE_DIR, BUILD_DIR, BIN required")
endif()

file(REMOVE_RECURSE "${BIN}")
file(MAKE_DIRECTORY "${BIN}")
set(_proj "${BIN}/project")

execute_process(
  COMMAND ${CMAKE_COMMAND}
    "-DSOURCE_DIR=${SOURCE_DIR}"
    "-DBUILD_DIR=${BUILD_DIR}"
    "-DPROJECT_DIR=${_proj}"
    -DNAME=module-deps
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

file(READ "${_proj}/.project" _pj)
string(FIND "${_pj}" "<name>code</name>" _p)
if(_p EQUAL -1)
  message(FATAL_ERROR "project tree has no linked 'code' folder:\n${_pj}")
endif()

file(READ "${_proj}/.cproject" _cp)
string(FIND "${_cp}" "kind=\"src\" path=\"code\"" _p)
if(_p EQUAL -1)
  message(FATAL_ERROR "project has no source entry for 'code'")
endif()
string(FIND "${_cp}" "code/infra/i1/inc" _p)
if(_p EQUAL -1)
  message(FATAL_ERROR "project is missing the i1 include path")
endif()
if(NOT _cp MATCHES "kind=\"inc\"")
  message(FATAL_ERROR "project has no include entries")
endif()
if(NOT _cp MATCHES "kind=\"mac\"")
  message(FATAL_ERROR "project has no predefined macros")
endif()

# XML well-formedness (optional; requires python3)
find_program(_py python3)
if(_py)
  execute_process(
    COMMAND "${_py}" -c "import sys,xml.etree.ElementTree as E;[E.parse(p) for p in sys.argv[1:]]"
            "${_proj}/.project" "${_proj}/.cproject"
    RESULT_VARIABLE _xr OUTPUT_VARIABLE _xo ERROR_VARIABLE _xe)
  if(NOT _xr EQUAL 0)
    message(FATAL_ERROR "generated XML is not well-formed:\n${_xo}\n${_xe}")
  endif()
endif()

message(STATUS "OK: Eclipse project generated with mirror tree and compile-db flags")

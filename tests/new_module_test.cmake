# Verify scripts/new_module.sh creates a module and inserts its declaration.
if(NOT DEFINED BIN OR NOT DEFINED ROOT)
  message(FATAL_ERROR "new_module_test.cmake: BIN, ROOT required")
endif()

file(REMOVE_RECURSE "${BIN}")
file(MAKE_DIRECTORY "${BIN}")
set(_cml "${BIN}/CMakeLists.txt")
file(WRITE "${_cml}" "cmake_minimum_required(VERSION 3.20)\n# modules\nmodule_deps_check()\n")

execute_process(
  COMMAND bash "${ROOT}/scripts/new_module.sh"
          --root "${BIN}" --cmake "${_cml}"
          code/tools/t9 code/infra/i1
  RESULT_VARIABLE r0 OUTPUT_VARIABLE o0 ERROR_VARIABLE e0)
if(NOT r0 EQUAL 0)
  message(FATAL_ERROR "new_module.sh failed:\n${o0}\n${e0}")
endif()

foreach(_f "code/tools/t9/inc/t9/t9.hpp" "code/tools/t9/src/t9.cpp")
  if(NOT EXISTS "${BIN}/${_f}")
    message(FATAL_ERROR "missing scaffold file: ${_f}")
  endif()
endforeach()
file(READ "${_cml}" _content)
string(FIND "${_content}" "module_deps(code/tools/t9 code/infra/i1)" _p)
if(_p EQUAL -1)
  message(FATAL_ERROR "declaration not inserted:\n${_content}")
endif()
string(FIND "${_content}" "module_deps_check()" _q)
if(_q EQUAL -1 OR _p GREATER _q)
  message(FATAL_ERROR "declaration must precede module_deps_check():\n${_content}")
endif()

# --exe scaffold
execute_process(
  COMMAND bash "${ROOT}/scripts/new_module.sh"
          --root "${BIN}" --cmake "${_cml}" --exe code/bin/bx
  RESULT_VARIABLE r1 OUTPUT_VARIABLE o1 ERROR_VARIABLE e1)
if(NOT r1 EQUAL 0)
  message(FATAL_ERROR "new_module.sh --exe failed:\n${o1}\n${e1}")
endif()
if(NOT EXISTS "${BIN}/code/bin/bx/src/main.cpp")
  message(FATAL_ERROR "missing --exe main.cpp")
endif()

message(STATUS "OK: new_module.sh scaffolds and inserts declarations")
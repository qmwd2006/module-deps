# gen_eclipse.cmake - generate an Eclipse CDT project from compile_commands.json.
#
# Usage:
#   cmake -DSOURCE_DIR=<repo> -DBUILD_DIR=<build> [-DPROJECT_DIR=<dir>]
#         [-DNAME=<name>] [-DCXX=c++] [-DCC=cc] [-DFORCE=1]
#         -P scripts/gen_eclipse.cmake
#
# The generated project uses linked resources for the source root's top-level
# entries, so Project Explorer mirrors the source tree. Include paths/defines
# come from compile_commands.json (the flags actually used to build), not from
# CMake's Eclipse generator heuristics.

cmake_minimum_required(VERSION 3.20)

if(NOT DEFINED SOURCE_DIR OR NOT DEFINED BUILD_DIR)
  message(FATAL_ERROR "gen_eclipse.cmake: SOURCE_DIR and BUILD_DIR are required")
endif()

get_filename_component(SOURCE_DIR "${SOURCE_DIR}" ABSOLUTE)
get_filename_component(BUILD_DIR "${BUILD_DIR}" ABSOLUTE)
if(NOT DEFINED PROJECT_DIR OR PROJECT_DIR STREQUAL "")
  set(PROJECT_DIR "${SOURCE_DIR}/.eclipse")
endif()
get_filename_component(PROJECT_DIR "${PROJECT_DIR}" ABSOLUTE)

if(NOT DEFINED NAME OR NAME STREQUAL "")
  get_filename_component(NAME "${SOURCE_DIR}" NAME)
endif()
if(NOT DEFINED CC OR CC STREQUAL "")
  set(CC "cc")
endif()
if(NOT DEFINED CXX OR CXX STREQUAL "")
  set(CXX "c++")
endif()
if(NOT DEFINED FORCE)
  set(FORCE 0)
endif()
if(NOT DEFINED CONFIG_NAME OR CONFIG_NAME STREQUAL "")
  set(CONFIG_NAME "Default")
endif()
if(NOT DEFINED BUILD_COMMAND OR BUILD_COMMAND STREQUAL "")
  set(BUILD_COMMAND "cmake")
endif()
if(NOT DEFINED BUILD_ARGUMENTS OR BUILD_ARGUMENTS STREQUAL "")
  set(BUILD_ARGUMENTS "--build ${BUILD_DIR} -j")
endif()
if(NOT DEFINED BUILD_LOCATION OR BUILD_LOCATION STREQUAL "")
  set(BUILD_LOCATION "${SOURCE_DIR}")
endif()

set(_db "${BUILD_DIR}/compile_commands.json")
if(NOT EXISTS "${_db}")
  message(FATAL_ERROR
    "gen_eclipse.cmake: '${_db}' not found.\n"
    "Configure with -DCMAKE_EXPORT_COMPILE_COMMANDS=ON and build once so generated headers exist.")
endif()

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
function(_md_xml_escape out value)
  set(_v "${value}")
  string(REPLACE "&" "&amp;" _v "${_v}")
  string(REPLACE "<" "&lt;" _v "${_v}")
  string(REPLACE ">" "&gt;" _v "${_v}")
  string(REPLACE "\"" "&quot;" _v "${_v}")
  set(${out} "${_v}" PARENT_SCOPE)
endfunction()

function(_md_abs out p base)
  if(IS_ABSOLUTE "${p}")
    cmake_path(NORMAL_PATH p OUTPUT_VARIABLE _r)
  else()
    cmake_path(ABSOLUTE_PATH p BASE_DIRECTORY "${base}" NORMALIZE OUTPUT_VARIABLE _r)
  endif()
  set(${out} "${_r}" PARENT_SCOPE)
endfunction()

function(_md_add_unique listvar value)
  set(_l "${${listvar}}")
  list(FIND _l "${value}" _idx)
  if(_idx EQUAL -1)
    list(APPEND _l "${value}")
    set(${listvar} "${_l}" PARENT_SCOPE)
  endif()
endfunction()

function(_md_is_under out p base)
  if(p STREQUAL base)
    set(${out} 1 PARENT_SCOPE)
    return()
  endif()
  string(LENGTH "${base}/" _bl)
  string(FIND "${p}" "${base}/" _pos)
  if(_pos EQUAL 0)
    set(${out} 1 PARENT_SCOPE)
  else()
    set(${out} 0 PARENT_SCOPE)
  endif()
endfunction()

# Query a compiler for built-in include dirs and predefined macros.
function(_md_compiler_info compiler lang out_incs out_defs)
  set(_incs "")
  set(_defs "")
  if(NOT compiler STREQUAL "")
    # Force C locale for compiler diagnostics. GCC/Clang translate the
    # "search starts here:" / "End of search list" markers; under zh_CN the
    # parser below would silently miss all built-in include directories.
    set(_md_env "${CMAKE_COMMAND}" -E env "LC_ALL=C" "LANG=C" "LANGUAGE=C")
    execute_process(
      COMMAND ${_md_env} "${compiler}" -E -v -x "${lang}" /dev/null
      RESULT_VARIABLE _r OUTPUT_QUIET ERROR_VARIABLE _err)
    if(_r EQUAL 0)
      string(REPLACE "\n" ";" _lines "${_err}")
      set(_in_search 0)
      foreach(_l IN LISTS _lines)
        if(_l MATCHES "search starts here:")
          set(_in_search 1)
        elseif(_l MATCHES "End of search list")
          set(_in_search 0)
        elseif(_in_search)
          string(STRIP "${_l}" _p)
          if(NOT _p STREQUAL "" AND NOT _p MATCHES "^\\(.*\\)$")
            list(APPEND _incs "${_p}")
          endif()
        endif()
      endforeach()
    endif()

    execute_process(
      COMMAND ${_md_env} "${compiler}" -dM -E -x "${lang}" /dev/null
      RESULT_VARIABLE _r2 OUTPUT_VARIABLE _mo ERROR_QUIET)
    if(_r2 EQUAL 0)
      string(REPLACE "\n" ";" _ml "${_mo}")
      foreach(_l IN LISTS _ml)
        if(_l MATCHES "^#define[ \t]+([^ \t]+)([ \t]+(.*))?$")
          set(_n "${CMAKE_MATCH_1}")
          set(_v "${CMAKE_MATCH_3}")
          if(_v STREQUAL "")
            set(_v "1")
          endif()
          string(APPEND _defs "${_n}\t${_v}\n")
        endif()
      endforeach()
    endif()
  endif()
  set(${out_incs} "${_incs}" PARENT_SCOPE)
  set(${out_defs} "${_defs}" PARENT_SCOPE)
endfunction()

# ---------------------------------------------------------------------------
# parse compile_commands.json
# ---------------------------------------------------------------------------
file(READ "${_db}" _json)
string(JSON _count ERROR_VARIABLE _json_err LENGTH "${_json}")
if(_json_err OR NOT _count GREATER 0)
  message(FATAL_ERROR "gen_eclipse.cmake: cannot parse '${_db}': ${_json_err}")
endif()

set(_inc_cpp "")
set(_inc_c "")
set(_def_cpp "")
set(_def_c "")
set(_std_cpp "")
set(_std_c "")
set(_source_top_dirs "")

math(EXPR _last "${_count} - 1")
foreach(_i RANGE 0 ${_last})
  string(JSON _file GET "${_json}" ${_i} "file")
  string(JSON _dir GET "${_json}" ${_i} "directory")

  string(JSON _cmd ERROR_VARIABLE _cmd_err GET "${_json}" ${_i} "command")
  if(NOT _cmd_err AND NOT _cmd STREQUAL "")
    separate_arguments(_tokens NATIVE_COMMAND "${_cmd}")
  else()
    string(JSON _argc ERROR_VARIABLE _argc_err LENGTH "${_json}" ${_i} "arguments")
    if(_argc_err OR NOT _argc GREATER 0)
      continue()
    endif()
    math(EXPR _alast "${_argc} - 1")
    set(_tokens "")
    foreach(_j RANGE 0 ${_alast})
      string(JSON _a GET "${_json}" ${_i} "arguments" ${_j})
      list(APPEND _tokens "${_a}")
    endforeach()
  endif()

  set(_lang "cpp")
  if(_file MATCHES "[.]c$")
    set(_lang "c")
  endif()

  set(_pending "")
  foreach(_t IN LISTS _tokens)
    if(_pending STREQUAL "I")
      _md_abs(_p "${_t}" "${_dir}")
      _md_add_unique(_inc_${_lang} "${_p}")
      set(_pending "")
      continue()
    elseif(_pending STREQUAL "isystem")
      _md_abs(_p "${_t}" "${_dir}")
      _md_add_unique(_inc_${_lang} "${_p}")
      set(_pending "")
      continue()
    elseif(_pending STREQUAL "D")
      _md_add_unique(_def_${_lang} "${_t}")
      set(_pending "")
      continue()
    endif()

    if(_t MATCHES "^-I(.+)$")
      _md_abs(_p "${CMAKE_MATCH_1}" "${_dir}")
      _md_add_unique(_inc_${_lang} "${_p}")
    elseif(_t STREQUAL "-I")
      set(_pending "I")
    elseif(_t MATCHES "^-isystem(.+)$")
      _md_abs(_p "${CMAKE_MATCH_1}" "${_dir}")
      _md_add_unique(_inc_${_lang} "${_p}")
    elseif(_t STREQUAL "-isystem")
      set(_pending "isystem")
    elseif(_t MATCHES "^-D(.+)$")
      _md_add_unique(_def_${_lang} "${CMAKE_MATCH_1}")
    elseif(_t STREQUAL "-D")
      set(_pending "D")
    elseif(_t MATCHES "^-std=(.+)$")
      set(_std_${_lang} "${CMAKE_MATCH_1}")
    elseif(_t MATCHES "^-iquote(.+)$")
      _md_abs(_p "${CMAKE_MATCH_1}" "${_dir}")
      _md_add_unique(_inc_${_lang} "${_p}")
    endif()
  endforeach()

  # remember which top-level source dir this file belongs to
  _md_abs(_abs_file "${_file}" "${_dir}")
  string(LENGTH "${SOURCE_DIR}/" _prefix_len)
  string(FIND "${_abs_file}" "${SOURCE_DIR}/" _pos)
  if(_pos EQUAL 0)
    string(SUBSTRING "${_abs_file}" ${_prefix_len} -1 _rel_file)
    string(FIND "${_rel_file}" "/" _slash)
    if(_slash GREATER -1)
      string(SUBSTRING "${_rel_file}" 0 ${_slash} _top)
      _md_add_unique(_source_top_dirs "${_top}")
    endif()
  endif()
endforeach()

# ---------------------------------------------------------------------------
# source tree layout
# ---------------------------------------------------------------------------
file(GLOB _children RELATIVE "${SOURCE_DIR}" "${SOURCE_DIR}/*")
set(_top_dirs "")
set(_top_files "")
foreach(_c IN LISTS _children)
  if(_c MATCHES "^[.]")
    continue()
  endif()
  set(_abs "${SOURCE_DIR}/${_c}")
  if(IS_DIRECTORY "${_abs}")
    if(_c MATCHES "^build($|[-_.])")
      continue()
    endif()
    if(_abs STREQUAL PROJECT_DIR)
      continue()
    endif()
    list(APPEND _top_dirs "${_c}")
  else()
    list(APPEND _top_files "${_c}")
  endif()
endforeach()

set(_root_mode 0)
set(_descendant 0)
set(_parent_n 0)
set(_project_mode "outside")
set(_project_rel "")
set(_project_top "")
set(_project_top_source 0)
set(_project_nested 0)

if(PROJECT_DIR STREQUAL SOURCE_DIR)
  set(_root_mode 1)
  set(_project_mode "root")
else()
  file(RELATIVE_PATH _up "${PROJECT_DIR}" "${SOURCE_DIR}")
  string(REGEX REPLACE "/+$" "" _up "${_up}")
  if(_up MATCHES "^[.][.](/[.][.])*$")
    set(_descendant 1)
    string(REPLACE "/" ";" _up_parts "${_up}")
    list(LENGTH _up_parts _parent_n)
  endif()

  file(RELATIVE_PATH _source_to_project "${SOURCE_DIR}" "${PROJECT_DIR}")
  string(REGEX REPLACE "/+$" "" _source_to_project "${_source_to_project}")
  if(NOT _source_to_project MATCHES "^\\.\\.(/|$)"
     AND NOT IS_ABSOLUTE "${_source_to_project}")
    set(_project_rel "${_source_to_project}")
    string(FIND "${_project_rel}" "/" _project_slash)
    if(_project_slash EQUAL -1)
      set(_project_top "${_project_rel}")
      set(_project_nested 0)
    else()
      string(SUBSTRING "${_project_rel}" 0 ${_project_slash} _project_top)
      set(_project_nested 1)
    endif()
    if(IS_DIRECTORY "${SOURCE_DIR}/${_project_top}"
       AND NOT _project_top MATCHES "^[.]"
       AND NOT _project_top MATCHES "^build($|[-_.])")
      set(_project_top_source 1)
      if(_project_nested)
        set(_project_mode "inside_nested")
      else()
        set(_project_mode "inside_top")
      endif()
    endif()
  endif()
endif()

# ---------------------------------------------------------------------------
# .project links
# ---------------------------------------------------------------------------
set(_links "")
if(NOT _root_mode)
  set(_links "  <linkedResources>\n")
  foreach(_item IN LISTS _top_dirs _top_files)
    set(_abs "${SOURCE_DIR}/${_item}")
    if(IS_DIRECTORY "${_abs}")
      set(_type 2)
    else()
      set(_type 1)
    endif()
    _md_xml_escape(_item_x "${_item}")
    if(_descendant)
      string(APPEND _links
        "    <link>\n      <name>${_item_x}</name>\n      <type>${_type}</type>\n"
        "      <locationURI>PARENT-${_parent_n}-PROJECT_LOC/${_item_x}</locationURI>\n    </link>\n")
    else()
      _md_xml_escape(_abs_x "${_abs}")
      string(APPEND _links
        "    <link>\n      <name>${_item_x}</name>\n      <type>${_type}</type>\n"
        "      <location>${_abs_x}</location>\n    </link>\n")
    endif()
  endforeach()
  string(APPEND _links "  </linkedResources>\n")
endif()

# ---------------------------------------------------------------------------
# source entries
# ---------------------------------------------------------------------------
set(_source_excl "build*|.git*|.eclipse*|**/CMakeFiles/*")
set(_source_meta_excl "**/.project|**/.cproject|**/.settings/**")
set(_source_paths "")

# If the project root is a top-level source directory (for example ft/),
# that directory is the project itself, not a linked child. Use ".", i.e. the
# project root, as its source entry so ft/** remains indexed.
if(_project_mode STREQUAL "inside_top")
  string(APPEND _source_paths
    "        <pathentry excluding=\"${_source_excl}|${_source_meta_excl}\" kind=\"src\" path=\".\"/>\n")
endif()

foreach(_d IN LISTS _top_dirs)
  _md_xml_escape(_d_x "${_d}")
  set(_entry_excl "${_source_excl}")
  if(_project_mode STREQUAL "inside_nested" AND _d STREQUAL _project_top)
    string(APPEND _entry_excl "|${_project_rel}/**|${_source_meta_excl}")
  endif()
  string(APPEND _source_paths
    "        <pathentry excluding=\"${_entry_excl}\" kind=\"src\" path=\"${_d_x}\"/>\n")
endforeach()

# ---------------------------------------------------------------------------
# include paths and macros
# ---------------------------------------------------------------------------
set(_sys_incs_cpp "")
set(_sys_incs_c "")
set(_builtin_defs_cpp "")
set(_builtin_defs_c "")
_md_compiler_info("${CXX}" "c++" _sys_incs_cpp _builtin_defs_cpp)
_md_compiler_info("${CC}" "c" _sys_incs_c _builtin_defs_c)

set(_all_incs "")
foreach(_p IN LISTS _inc_cpp _inc_c _sys_incs_cpp _sys_incs_c)
  _md_add_unique(_all_incs "${_p}")
endforeach()

set(_includes "")
foreach(_p IN LISTS _all_incs)
  _md_is_under(_under_src "${_p}" "${SOURCE_DIR}")
  _md_is_under(_under_build "${_p}" "${BUILD_DIR}")
  if(_under_src OR _under_build)
    set(_sys "false")
  else()
    set(_sys "true")
  endif()
  _md_xml_escape(_p_x "${_p}")
  string(APPEND _includes
    "        <pathentry include=\"${_p_x}\" kind=\"inc\" path=\"\" system=\"${_sys}\"/>\n")
endforeach()

set(_macro_names "")
set(_macros "")
foreach(_d IN LISTS _def_cpp _def_c)
  if(_d MATCHES "^([^=]+)=(.*)$")
    set(_n "${CMAKE_MATCH_1}")
    set(_v "${CMAKE_MATCH_2}")
  else()
    set(_n "${_d}")
    set(_v "1")
  endif()
  list(FIND _macro_names "${_n}" _mi)
  if(_mi EQUAL -1)
    list(APPEND _macro_names "${_n}")
    _md_xml_escape(_n_x "${_n}")
    _md_xml_escape(_v_x "${_v}")
    string(APPEND _macros
      "        <pathentry kind=\"mac\" name=\"${_n_x}\" path=\"\" value=\"${_v_x}\"/>\n")
  endif()
endforeach()

foreach(_defs IN LISTS _builtin_defs_cpp _builtin_defs_c)
  string(REPLACE "\n" ";" _def_lines "${_defs}")
  foreach(_line IN LISTS _def_lines)
    if(_line MATCHES "^([^\t]+)\t(.*)$")
      set(_n "${CMAKE_MATCH_1}")
      set(_v "${CMAKE_MATCH_2}")
      list(FIND _macro_names "${_n}" _mi)
      if(_mi EQUAL -1)
        list(APPEND _macro_names "${_n}")
        _md_xml_escape(_n_x "${_n}")
        _md_xml_escape(_v_x "${_v}")
        string(APPEND _macros
          "        <pathentry kind=\"mac\" name=\"${_n_x}\" path=\"\" value=\"${_v_x}\"/>\n")
      endif()
    endif()
  endforeach()
endforeach()

# ---------------------------------------------------------------------------
# render templates
# ---------------------------------------------------------------------------
set(_tpl_dir "${CMAKE_CURRENT_LIST_DIR}/../cmake/eclipse")
cmake_path(ABSOLUTE_PATH _tpl_dir NORMALIZE OUTPUT_VARIABLE _tpl_dir)
foreach(_tpl "project.in" "cproject.in")
  if(NOT EXISTS "${_tpl_dir}/${_tpl}")
    message(FATAL_ERROR "gen_eclipse.cmake: template missing: ${_tpl_dir}/${_tpl}")
  endif()
endforeach()
file(READ "${_tpl_dir}/project.in" _project_tpl)
file(READ "${_tpl_dir}/cproject.in" _cproject_tpl)

set(ECL_PROJECT_NAME "${NAME}")
set(ECL_CONFIG_NAME "${CONFIG_NAME}")
set(ECL_BUILD_COMMAND "${BUILD_COMMAND}")
set(ECL_BUILD_ARGUMENTS "${BUILD_ARGUMENTS}")
set(ECL_BUILD_LOCATION "${BUILD_LOCATION}")
set(ECL_CXX "${CXX}")
set(ECL_LINKS "${_links}")
set(ECL_SOURCE_PATHS "${_source_paths}")
set(ECL_MACROS "${_macros}")
set(ECL_INCLUDES "${_includes}")

string(CONFIGURE "${_project_tpl}" _project_out @ONLY)
string(CONFIGURE "${_cproject_tpl}" _cproject_out @ONLY)

# refuse to clobber a user's own project files
foreach(_f ".project" ".cproject")
  if(EXISTS "${PROJECT_DIR}/${_f}")
    file(READ "${PROJECT_DIR}/${_f}" _old)
    string(FIND "${_old}" "module_deps_eclipse" _mark)
    if(_mark EQUAL -1 AND NOT FORCE)
      message(FATAL_ERROR
        "gen_eclipse.cmake: '${PROJECT_DIR}/${_f}' exists and was not generated by "
        "module_deps_eclipse; pass -DFORCE=1 to overwrite")
    endif()
  endif()
endforeach()

file(MAKE_DIRECTORY "${PROJECT_DIR}")
file(WRITE "${PROJECT_DIR}/.project" "${_project_out}")
file(WRITE "${PROJECT_DIR}/.cproject" "${_cproject_out}")
file(MAKE_DIRECTORY "${PROJECT_DIR}/.settings")
file(WRITE "${PROJECT_DIR}/.settings/org.eclipse.cdt.core.prefs"
  "eclipse.preferences.version=1\nindexer/indexAllFiles=true\n")

message(STATUS "module_deps_eclipse: wrote ${PROJECT_DIR}/.project and .cproject")
message(STATUS "  project=${NAME}  links=${_top_dirs},${_top_files}")
message(STATUS "  includes=${_all_incs}")

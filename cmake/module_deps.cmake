# module_deps.cmake
# -----------------------------------------------------------------------------
# Convention
#   A "module" is any directory that contains an `inc/` and/or a `src/`:
#
#       <module>/inc   -> public headers (the include root handed to consumers)
#       <module>/src   -> implementation sources
#
#   Target kind is inferred from the directory contents:
#       * `src/` contains a `main.*`  -> executable
#       * `src/` present (no main)    -> STATIC library
#       * only `inc/`                 -> INTERFACE (header-only) library
#
# API
#       module_deps(<module> [<dependency> ...])
#
#   Declares <module> and the exact set of modules it is allowed to include
#   (and link). The first argument is the module being defined; every following
#   argument is a module it depends on.
#
#       module_deps(code/infra/i1)
#       module_deps(code/tools/t1 code/infra/i1)
#       module_deps(code/tools/t2 code/tools/t1)
#       module_deps(code/bin/b1  code/tools/t1 code/tools/t2)
#
# Include visibility rules (enforced by the compiler, not by convention):
#   * A module compiles with exactly two kinds of include roots:
#         - its own  <module>/inc
#         - the <dep>/inc of every module listed in its module_deps() call
#   * Dependencies are NOT transitive. If t2 -> t1 -> i1, a file in t2 may
#     include t1's headers but NOT i1's headers unless t2 lists i1 itself.
#   * A module therefore cannot include a header of a module it did not
#     declare: the header simply is not on the include path and compilation
#     fails with "file not found".
#
# Ordering: module_deps() may be called in any order. Linking is resolved once,
# after the whole source directory has been processed (via cmake_language(DEFER)),
# so a module may be declared before or after the modules it depends on. Every
# dependency must eventually be declared somewhere in the project.
#
# Configuration:
#   MODULE_DEPS_SOURCE_ROOT (cache PATH)
#     Root used to resolve relative module paths. Defaults to CMAKE_SOURCE_DIR.
# -----------------------------------------------------------------------------

cmake_minimum_required(VERSION 3.20)

include_guard(GLOBAL)

set(MODULE_DEPS_SOURCE_ROOT "${CMAKE_SOURCE_DIR}" CACHE PATH
    "Root against which relative module paths passed to module_deps() are resolved")

# Map a module path ("code/tools/t1") to a legal CMake target name
# ("code__tools__t1").
function(_module_deps_target_name out module)
  string(REPLACE "/" "__" _name "${module}")
  string(REPLACE "\\\\" "__" _name "${_name}")
  string(REPLACE ":" "__" _name "${_name}")
  string(REPLACE " " "_"  _name "${_name}")
  set(${out} "${_name}" PARENT_SCOPE)
endfunction()

function(_module_deps_module_dir out module)
  if(IS_ABSOLUTE "${module}")
    set(_dir "${module}")
  else()
    set(_dir "${MODULE_DEPS_SOURCE_ROOT}/${module}")
  endif()
  cmake_path(NORMAL_PATH _dir)
  set(${out} "${_dir}" PARENT_SCOPE)
endfunction()

# Resolve every recorded dependency -> target link, once, at the end of the
# top-level directory scope so declaration order does not matter.
function(_module_deps_finalize)
  get_property(_modules GLOBAL PROPERTY MODULE_DEPS_MODULES)
  if(NOT _modules)
    return()
  endif()

  foreach(_module IN LISTS _modules)
    _module_deps_target_name(_tgt "${_module}")
    if(NOT TARGET "${_tgt}")
      continue()
    endif()

    get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_tgt}")
    if(NOT _deps)
      continue()
    endif()

    get_target_property(_ttype "${_tgt}" TYPE)
    if(_ttype STREQUAL "INTERFACE_LIBRARY")
      message(FATAL_ERROR
        "module_deps: internal error: header-only module '${_module}' "
        "has dependencies (rejected at declaration)")
    endif()
    foreach(_dep IN LISTS _deps)
      _module_deps_target_name(_dtgt "${_dep}")
      if(NOT TARGET "${_dtgt}")
        message(FATAL_ERROR
          "module_deps: module '${_module}' depends on '${_dep}', "
          "which was never declared with module_deps()")
      endif()
      # PRIVATE: the dependency's include roots are used to build *this*
      # target, but are NOT re-exported to targets linking this one.
      # -> header include visibility does not chain.
      target_link_libraries("${_tgt}" PRIVATE "${_dtgt}")
    endforeach()
  endforeach()
endfunction()

function(module_deps module)
  # Normalize paths (trailing slashes, "//", "./" ...) so that the same module
  # spelled slightly differently maps to one target name.
  cmake_path(NORMAL_PATH module)
  set(_deps ${ARGN})
  set(_normalized_deps "")
  foreach(_dep ${_deps})
    cmake_path(NORMAL_PATH _dep)
    list(APPEND _normalized_deps "${_dep}")
  endforeach()
  set(_deps ${_normalized_deps})

  _module_deps_module_dir(_dir "${module}")
  if(NOT IS_DIRECTORY "${_dir}")
    message(FATAL_ERROR "module_deps: module directory not found: '${_dir}'")
  endif()

  set(_inc "${_dir}/inc")
  set(_src "${_dir}/src")
  if(NOT IS_DIRECTORY "${_inc}" AND NOT IS_DIRECTORY "${_src}")
    message(FATAL_ERROR
      "module_deps: '${_dir}' is not a module (needs an inc/ or src/ directory)")
  endif()

  _module_deps_target_name(_tgt "${module}")
  if(TARGET "${_tgt}")
    message(FATAL_ERROR "module_deps: module '${module}' declared more than once")
  endif()

  # Collect sources and decide the target kind.
  set(_sources "")
  set(_is_exe FALSE)
  if(IS_DIRECTORY "${_src}")
    file(GLOB_RECURSE _sources CONFIGURE_DEPENDS
      "${_src}/*.cpp" "${_src}/*.cc" "${_src}/*.cxx" "${_src}/*.c")
    file(GLOB _main_sources
      "${_src}/main.cpp" "${_src}/main.cc" "${_src}/main.cxx" "${_src}/main.c")
    if(_main_sources)
      set(_is_exe TRUE)
    endif()
  endif()

  if(_is_exe)
    if(NOT _sources)
      message(FATAL_ERROR "module_deps: executable '${module}' has no sources")
    endif()
    add_executable("${_tgt}" ${_sources})
    if(IS_DIRECTORY "${_inc}")
      target_include_directories("${_tgt}" PRIVATE "${_inc}")
    endif()
  elseif(IS_DIRECTORY "${_src}")
    add_library("${_tgt}" STATIC ${_sources})
    if(IS_DIRECTORY "${_inc}")
      target_include_directories("${_tgt}" PUBLIC "$<BUILD_INTERFACE:${_inc}>")
    endif()
  else()
    add_library("${_tgt}" INTERFACE)
    target_include_directories("${_tgt}" INTERFACE "$<BUILD_INTERFACE:${_inc}>")
  endif()

  # Enforce: header dependencies are NOT transitive. A header-only module has no
  # translation unit of its own; a dependency it declared could only ever reach
  # consumers through its public headers, i.e. transitively. Reject that.
  if(NOT _is_exe AND NOT IS_DIRECTORY "${_src}" AND _deps)
    message(FATAL_ERROR
      "module_deps: header-only module '${module}' cannot declare dependencies "
      "('${_deps}'). Header include dependencies are not transitive. Give the "
      "module a src/ directory (so it becomes a compiled library), or move the "
      "shared headers into a compiled module.")
  endif()

  # Record for deferred linking.
  set_property(GLOBAL APPEND PROPERTY MODULE_DEPS_MODULES "${module}")
  set_property(GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_tgt}" "${_deps}")

  get_property(_scheduled GLOBAL PROPERTY MODULE_DEPS_FINALIZE_SCHEDULED)
  if(NOT _scheduled)
    set_property(GLOBAL PROPERTY MODULE_DEPS_FINALIZE_SCHEDULED TRUE)
    cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _module_deps_finalize)
  endif()
endfunction()

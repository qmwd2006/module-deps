# module_deps.cmake
# -----------------------------------------------------------------------------
# Convention
#   A "module" is any directory that contains an `inc/`, `src/` and/or `proto/`:
#
#       <module>/inc   -> public headers (the include root handed to consumers)
#       <module>/src   -> implementation sources
#       <module>/proto -> *.proto files; protoc generates .pb.cc (compiled in) and
#                         .pb.h (exposed as public headers). Protobuf is linked
#                         PUBLIC so consumers get protobuf headers/libs.
#
#   Target kind is inferred from the directory contents:
#       * `src/` contains a `main.*`        -> executable
#       * `src/` (no main) or `proto/`      -> STATIC library
#       * only `inc/`                       -> INTERFACE (header-only) library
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
#       module_deps_link(<module> [PUBLIC|PRIVATE|INTERFACE] <target> ...)  # external/imported targets
#       module_deps_check([STRICT_PUBLIC_HEADERS])   # default-enforced; strict adds public-header rules
#       module_deps_default_options([DEFINITIONS ...] [PUBLIC_DEFINITIONS ...]
#                                   [CXX_DEFINITIONS ...] [C_DEFINITIONS ...]
#                                   [COMPILE_OPTIONS ...]
#                                   [CXX_COMPILE_OPTIONS ...] [C_COMPILE_OPTIONS ...]
#                                   [LINK_OPTIONS ...] [LINK_DIRS ...]
#                                   [LINK_LIBRARIES ...]
#                                   [INCLUDE <module-prefix>...] [EXCLUDE <module-prefix>...])
#       module_deps_options(<module>
#                            [DEFINITIONS ...] [CXX_DEFINITIONS ...] [C_DEFINITIONS ...]
#                            [COMPILE_OPTIONS ...] [CXX_COMPILE_OPTIONS ...] [C_COMPILE_OPTIONS ...]
#                            [LINK_OPTIONS ...] [LINK_DIRS ...] [STANDARD <n>] [UNITY ON|OFF]
#                            [PRIVATE_INCLUDE <dir>...] [INTERNAL_INCLUDE <dir>...] [GENERATED_INCLUDE <dir>...])
#       module_deps_layers(<layer-prefix> ...)       # bottom -> top; deps may only go same/lower
#       module_deps_test(<module>)                   # <module>/test/*.cpp + GTest + ctest
#       module_deps_ft(<ft-module> [deps...])        # ft/ functional tests + GTest + ctest
#       module_deps_bench(<module>)                  # <module>/bench/*.cpp + Google Benchmark
#       module_deps_install([NAMESPACE <ns>] [PACKAGE <name>] [FIND_DEPENDENCIES <pkg>...])
#       module_deps_export_graph(<file> [JSON|DOT|MERMAID] [NAMESPACE <ns>])
#       module_deps_export_includes(<file> [NAMESPACE <ns>])   # declared vs actual include edges
#
# Multiplexing in one build (monorepo): call module_deps_namespace(<name> [ROOT <dir>])
# in a component directory before its module_deps() calls. Each namespace gets its
# own source root, target-name prefix (<ns>__...), registry, graph and package, so
# components may reuse identical module paths without colliding.
#
# Graph validation (configure-time errors): self-dependency, dependency cycles,
# depending on an executable module, and (via module_deps_check) includes that
# reach a module not declared as a dependency.
#
# Include visibility rules (enforced by the compiler, not by convention):
#   * Public headers live in <module>/inc and are visible to direct dependents.
#   * PRIVATE_INCLUDE roots are visible only while compiling the module itself.
#   * INTERNAL_INCLUDE roots are visible to the module and its direct dependents,
#     but are never exported to public consumers.
#   * GENERATED_INCLUDE roots are build-interface include roots (generated
#     headers) exposed like inc/ to direct dependents; not installed unless the
#     module installs them explicitly.
#   * A module compiles with its own include roots plus the public/generated/
#     internal include roots of every module listed in its module_deps() call.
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
#   MODULE_DEPS_SOURCE_ROOT (variable, optional)
#     Root used to resolve relative module paths. Defaults to CMAKE_SOURCE_DIR.
#     Set it before include(module_deps) to override. The effective value is kept
#     in a global property so it is visible from every directory scope.
# -----------------------------------------------------------------------------

cmake_minimum_required(VERSION 3.20)

include_guard(GLOBAL)

if(NOT DEFINED MODULE_DEPS_SOURCE_ROOT)
  set(MODULE_DEPS_SOURCE_ROOT "${CMAKE_SOURCE_DIR}")
endif()
cmake_path(NORMAL_PATH MODULE_DEPS_SOURCE_ROOT)
set_property(GLOBAL PROPERTY MODULE_DEPS_SOURCE_ROOT "${MODULE_DEPS_SOURCE_ROOT}")

# Optional ccache for every project that includes module_deps (affects targets
# created after this point). Respects an already-configured compiler launcher.
option(MODULE_DEPS_USE_CCACHE "Use ccache for compilation when available" ON)
if(NOT DEFINED CCACHE_PROGRAM)
  find_program(CCACHE_PROGRAM ccache)
endif()
if(MODULE_DEPS_USE_CCACHE AND CCACHE_PROGRAM AND NOT CMAKE_CXX_COMPILER_LAUNCHER)
  set(CMAKE_C_COMPILER_LAUNCHER   "${CCACHE_PROGRAM}")
  set(CMAKE_CXX_COMPILER_LAUNCHER "${CCACHE_PROGRAM}")
  message(STATUS "module_deps: using ccache (${CCACHE_PROGRAM})")
endif()

# --- namespace support --------------------------------------------------------
# A "namespace" isolates a set of modules (its own source root, target-name
# prefix, registry, graph, package). Default is "" (no prefix), preserving the
# single-project behavior. Use module_deps_namespace(<name> [ROOT <dir>]) in a
# component directory before its module_deps() calls.
if(NOT DEFINED MODULE_DEPS_NAMESPACE)
  set(MODULE_DEPS_NAMESPACE "")
endif()

function(_module_deps_ns_key out ns)
  if("${ns}" STREQUAL "")
    set(${out} "DEFAULT" PARENT_SCOPE)
  else()
    string(REGEX REPLACE "[^A-Za-z0-9_]" "_" _k "${ns}")
    set(${out} "${_k}" PARENT_SCOPE)
  endif()
endfunction()

function(_module_deps_register_namespace ns root)
  _module_deps_ns_key(_key "${ns}")
  get_property(_list GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
  list(FIND _list "${_key}" _i)
  if(_i EQUAL -1)
    set_property(GLOBAL APPEND PROPERTY MODULE_DEPS_NS_LIST "${_key}")
  endif()
  set_property(GLOBAL PROPERTY "MODULE_DEPS_NSNAME_${_key}" "${ns}")
  if(NOT "${root}" STREQUAL "")
    cmake_path(NORMAL_PATH root)
    set_property(GLOBAL PROPERTY "MODULE_DEPS_ROOT_${_key}" "${root}")
  endif()
endfunction()

function(module_deps_namespace name)
  cmake_parse_arguments(_ND "" "ROOT" "" ${ARGN})
  set(MODULE_DEPS_NAMESPACE "${name}" PARENT_SCOPE)
  if(_ND_ROOT)
    cmake_path(NORMAL_PATH _ND_ROOT)
    set(MODULE_DEPS_SOURCE_ROOT "${_ND_ROOT}" PARENT_SCOPE)
  endif()
  _module_deps_register_namespace("${name}" "${_ND_ROOT}")
endfunction()

# Declare layer prefixes for the current namespace, ordered bottom -> top.
# Dependencies may only point to the same or a lower layer.
function(module_deps_layers)
  if(NOT ARGN)
    return()
  endif()
  _module_deps_register_namespace("${MODULE_DEPS_NAMESPACE}" "${MODULE_DEPS_SOURCE_ROOT}")
  _module_deps_ns_key(_nk "${MODULE_DEPS_NAMESPACE}")
  set_property(GLOBAL PROPERTY "MODULE_DEPS_LAYERS_${_nk}" "${ARGN}")
endfunction()

# Return the index of the longest declared layer prefix matching `mod`, or -1.
function(_module_deps_layer_index out mod)
  _module_deps_ns_key(_nk "${MODULE_DEPS_NAMESPACE}")
  get_property(_layers GLOBAL PROPERTY "MODULE_DEPS_LAYERS_${_nk}")
  set(_bestlen -1)
  set(_bestidx -1)
  set(_i 0)
  foreach(_l IN LISTS _layers)
    set(_match FALSE)
    if("${mod}" STREQUAL "${_l}")
      set(_match TRUE)
    else()
      string(FIND "${mod}" "${_l}/" _pp)
      if(_pp EQUAL 0)
        set(_match TRUE)
      endif()
    endif()
    if(_match)
      string(LENGTH "${_l}" _ll)
      if(_ll GREATER _bestlen)
        set(_bestlen "${_ll}")
        set(_bestidx "${_i}")
      endif()
    endif()
    math(EXPR _i "${_i}+1")
  endforeach()
  set(${out} "${_bestidx}" PARENT_SCOPE)
endfunction()

# Map a module path ("code/tools/t1") to a legal CMake target name. Under a
# namespace the target is prefixed: "<ns>__code_tools_t1".
function(_module_deps_plain_target out module)
  string(REPLACE "/" "_" _name "${module}")
  string(REPLACE "\\\\" "_" _name "${_name}")
  string(REPLACE ":" "_" _name "${_name}")
  string(REPLACE " " "_" _name "${_name}")
  if(DEFINED MODULE_DEPS_NAMESPACE AND NOT "${MODULE_DEPS_NAMESPACE}" STREQUAL "")
    _module_deps_ns_key(_nsk "${MODULE_DEPS_NAMESPACE}")
    set(_name "${_nsk}__${_name}")
  endif()
  set(${out} "${_name}" PARENT_SCOPE)
endfunction()

# Stable property key for a module's resolved target (namespace-scoped).
function(_module_deps_tgt_map_key out module)
  _module_deps_ns_key(_nk "${MODULE_DEPS_NAMESPACE}")
  string(SHA1 _h "${module}")
  set(${out} "MODULE_DEPS_TGT_${_nk}_${_h}" PARENT_SCOPE)
endfunction()

# Resolve module -> target, honoring any collision-disambiguated name recorded
# at declaration time. Falls back to the plain sanitized name.
function(_module_deps_target_lookup out module)
  _module_deps_tgt_map_key(_k "${module}")
  get_property(_mapped GLOBAL PROPERTY "${_k}")
  if(NOT "${_mapped}" STREQUAL "")
    set(${out} "${_mapped}" PARENT_SCOPE)
  else()
    _module_deps_plain_target(_plain "${module}")
    set(${out} "${_plain}" PARENT_SCOPE)
  endif()
endfunction()

function(_module_deps_module_dir out module)
  if(DEFINED MODULE_DEPS_SOURCE_ROOT AND NOT "${MODULE_DEPS_SOURCE_ROOT}" STREQUAL "")
    set(_root "${MODULE_DEPS_SOURCE_ROOT}")
  else()
    get_property(_root GLOBAL PROPERTY MODULE_DEPS_SOURCE_ROOT)
  endif()
  if(IS_ABSOLUTE "${module}")
    set(_dir "${module}")
  else()
    set(_dir "${_root}/${module}")
  endif()
  cmake_path(NORMAL_PATH _dir)
  set(${out} "${_dir}" PARENT_SCOPE)
endfunction()

# Collect, for a module's protoc invocation and its own compilation, the proto
# source dirs and generated-header dirs of its transitive module dependencies
# (same namespace). This lets `import "other.proto"` resolve across modules while
# keeping consumers' include visibility non-transitive (a consumer that compiles
# such a generated header must declare the imported module too).
function(_module_deps_proto_deps out_gendirs out_protopaths)
  set(_gendirs "")
  set(_protopaths "")
  set(_visited "")
  set(_queue ${ARGN})
  while(_queue)
    list(POP_FRONT _queue _d)
    list(FIND _visited "${_d}" _v)
    if(NOT _v EQUAL -1)
      continue()
    endif()
    list(APPEND _visited "${_d}")
    _module_deps_target_lookup(_dt "${_d}")
    get_property(_dir GLOBAL PROPERTY "MODULE_DEPS_DIR_${_dt}")
    if(_dir AND IS_DIRECTORY "${_dir}/proto")
      list(APPEND _protopaths "${_dir}/proto")
    endif()
    get_property(_gd GLOBAL PROPERTY "MODULE_DEPS_PROTO_${_dt}")
    if(_gd)
      list(APPEND _gendirs "${_gd}")
    endif()
    get_property(_dd GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_dt}")
    foreach(_x IN LISTS _dd)
      list(APPEND _queue "${_x}")
    endforeach()
  endwhile()
  if(_gendirs)
    list(REMOVE_DUPLICATES _gendirs)
  endif()
  if(_protopaths)
    list(REMOVE_DUPLICATES _protopaths)
  endif()
  set(${out_gendirs} "${_gendirs}" PARENT_SCOPE)
  set(${out_protopaths} "${_protopaths}" PARENT_SCOPE)
endfunction()

# Resolve every recorded dependency -> target link, once, at the end of the
# top-level directory scope so declaration order does not matter.
function(_module_deps_finalize)
  get_property(_nslist GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
  if(NOT _nslist)
    return()
  endif()

  # Reject self-dependencies and cycles with a clear message.
  _module_deps_check_graph()

  # Enforce the include visibility check by default per namespace: run the
  # non-strict check if any namespace has not been explicitly checked.
  set(_need_check FALSE)
  get_property(_nslist0 GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
  foreach(_nk0 IN LISTS _nslist0)
    get_property(_chk GLOBAL PROPERTY "MODULE_DEPS_CHECKED_${_nk0}")
    if(NOT _chk)
      set(_need_check TRUE)
    endif()
  endforeach()
  if(_need_check)
    module_deps_check()
  endif()

  foreach(_nk IN LISTS _nslist)
    get_property(_ns GLOBAL PROPERTY "MODULE_DEPS_NSNAME_${_nk}")
    set(MODULE_DEPS_NAMESPACE "${_ns}")
    get_property(_modules GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_module IN LISTS _modules)
      _module_deps_target_lookup(_tgt "${_module}")
      if(NOT TARGET "${_tgt}")
        continue()
      endif()

      get_property(_layers GLOBAL PROPERTY "MODULE_DEPS_LAYERS_${_nk}")
      set(_mi -1)
      if(_layers)
        _module_deps_layer_index(_mi "${_module}")
        if(_mi EQUAL -1)
          message(FATAL_ERROR
            "module_deps: module '${_module}' is not under any declared layer")
        endif()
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
        _module_deps_target_lookup(_dtgt "${_dep}")
        if(NOT TARGET "${_dtgt}")
          message(FATAL_ERROR
            "module_deps: module '${_module}' depends on '${_dep}', "
            "which was never declared with module_deps()")
        endif()
        get_target_property(_dtype "${_dtgt}" TYPE)
        if(_dtype STREQUAL "EXECUTABLE")
          message(FATAL_ERROR
            "module_deps: module '${_module}' depends on '${_dep}', which is an "
            "executable; only library modules can be depended on")
        endif()
        if(_layers)
          _module_deps_layer_index(_di "${_dep}")
          if(_di EQUAL -1)
            message(FATAL_ERROR
              "module_deps: dependency '${_dep}' is not under any declared layer")
          endif()
          if(_di GREATER _mi)
            list(GET _layers ${_mi} _ml)
            list(GET _layers ${_di} _dl)
            message(FATAL_ERROR
              "module_deps: layer violation: '${_module}' (${_ml}) cannot depend on "
              "higher layer '${_dep}' (${_dl})")
          endif()
        endif()
        # INTERNAL_INCLUDE roots are module-to-module headers: visible while
        # compiling this target and its direct dependents, but not exported to
        # public consumers. Inject them explicitly because the dependency is
        # linked PRIVATE.
        get_property(_dint GLOBAL PROPERTY "MODULE_DEPS_INTERNAL_INCS_${_dtgt}")
        if(_dint)
          target_include_directories("${_tgt}" PRIVATE ${_dint})
        endif()
        # PRIVATE: the dependency's include roots are used to build *this*
        # target, but are NOT re-exported to targets linking this one.
        # -> header include visibility does not chain.
        target_link_libraries("${_tgt}" PRIVATE "${_dtgt}")
      endforeach()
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
  if(_deps)
    list(REMOVE_DUPLICATES _deps)
  endif()

  _module_deps_module_dir(_dir "${module}")
  if(NOT IS_DIRECTORY "${_dir}")
    message(FATAL_ERROR "module_deps: module directory not found: '${_dir}'")
  endif()

  set(_inc "${_dir}/inc")
  set(_src "${_dir}/src")
  set(_proto_dir "${_dir}/proto")
  if(NOT IS_DIRECTORY "${_inc}" AND NOT IS_DIRECTORY "${_src}" AND NOT IS_DIRECTORY "${_proto_dir}")
    message(FATAL_ERROR
      "module_deps: '${_dir}' is not a module (needs an inc/, src/ or proto/ directory)")
  endif()

  _module_deps_target_lookup(_tgt "${module}")
  _module_deps_tgt_map_key(_tkey "${module}")
  get_property(_mapped GLOBAL PROPERTY "${_tkey}")
  if(NOT "${_mapped}" STREQUAL "")
    message(FATAL_ERROR "module_deps: module '${module}' declared more than once")
  endif()
  if(TARGET "${_tgt}")
    # Another module's sanitized name collides: disambiguate deterministically.
    _module_deps_plain_target(_base "${module}")
    string(SHA1 _h "${module}")
    string(SUBSTRING "${_h}" 0 8 _short)
    set(_tgt "${_base}_${_short}")
    set(_n 2)
    while(TARGET "${_tgt}")
      set(_tgt "${_base}_${_short}_${_n}")
      math(EXPR _n "${_n}+1")
    endwhile()
    message(STATUS "module_deps: target-name collision for '${module}'; using '${_tgt}'")
  endif()
  set_property(GLOBAL PROPERTY "${_tkey}" "${_tgt}")

  # Collect sources and decide the target kind.
  set(_arch "${MODULE_DEPS_TARGET_ARCH}")
  if(_arch STREQUAL "")
    set(_arch "${CMAKE_SYSTEM_PROCESSOR}")
  endif()
  set(_sources "")
  set(_is_exe FALSE)
  if(IS_DIRECTORY "${_src}")
    file(GLOB_RECURSE _sources CONFIGURE_DEPENDS
      "${_src}/*.cpp" "${_src}/*.cc" "${_src}/*.cxx" "${_src}/*.c")
    # Architecture-specific sources: src/arch/common + src/arch/<arch>.
    # Everything else under src/arch/ belongs to another target architecture.
    list(FILTER _sources EXCLUDE REGEX "/src/arch/")
    if(IS_DIRECTORY "${_src}/arch")
      foreach(_ad IN ITEMS common "${_arch}")
        file(GLOB_RECURSE _arch_sources CONFIGURE_DEPENDS
          "${_src}/arch/${_ad}/*.cpp" "${_src}/arch/${_ad}/*.cc"
          "${_src}/arch/${_ad}/*.cxx" "${_src}/arch/${_ad}/*.c")
        list(APPEND _sources ${_arch_sources})
      endforeach()
    endif()
    file(GLOB _main_sources
      "${_src}/main.cpp" "${_src}/main.cc" "${_src}/main.cxx" "${_src}/main.c")
    if(_main_sources)
      set(_is_exe TRUE)
    endif()
  endif()

  # C sources require the C language. It cannot be enabled from inside a
  # function, so give a clear error if the project did not enable C.
  if(_sources)
    foreach(_s IN LISTS _sources)
      if(_s MATCHES "\\.c$")
        if(NOT CMAKE_C_COMPILER_LOADED)
          message(FATAL_ERROR
            "module_deps: module '${module}' has C sources but the C language is not "
            "enabled; add C to project(... LANGUAGES C CXX) or call enable_language(C) "
            "in this directory before module_deps().")
        endif()
        break()
      endif()
    endforeach()
  endif()

  # Protobuf: *.proto under <module>/proto are generated with protoc, compiled
  # into the module, and their generated .pb.h are part of the module headers.
  set(_has_proto FALSE)
  set(_gen_dir "")
  if(IS_DIRECTORY "${_proto_dir}")
    file(GLOB_RECURSE _proto_files "${_proto_dir}/*.proto")
    if(_proto_files)
      set(_has_proto TRUE)
      _module_deps_enable_protobuf()
      get_property(_protoc GLOBAL PROPERTY MODULE_DEPS_PROTOC)
      get_property(_protobuf_target GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_TARGET)
      set(_gen_dir "${CMAKE_CURRENT_BINARY_DIR}/module_deps_gen/${_tgt}")
      file(MAKE_DIRECTORY "${_gen_dir}")
      set(_proto_ctx "--proto_path=${_proto_dir}")
      get_property(_pb_paths GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_PROTO_PATHS)
      foreach(_pi IN LISTS _pb_paths)
        list(APPEND _proto_ctx "--proto_path=${_pi}")
      endforeach()
      # Allow import "other.proto" from direct/transitive module dependencies.
      set(_pb_dep_gendirs "")
      _module_deps_proto_deps(_pb_dep_gendirs _pb_dep_protopaths ${_deps})
      foreach(_pp IN LISTS _pb_dep_protopaths)
        list(APPEND _proto_ctx "--proto_path=${_pp}")
      endforeach()
      foreach(_proto IN LISTS _proto_files)
        file(RELATIVE_PATH _rel "${_proto_dir}" "${_proto}")
        string(REGEX REPLACE "\\.proto$" "" _relbase "${_rel}")
        get_filename_component(_reldir "${_relbase}" DIRECTORY)
        if(_reldir)
          file(MAKE_DIRECTORY "${_gen_dir}/${_reldir}")
        endif()
        set(_pb_cc "${_gen_dir}/${_relbase}.pb.cc")
        set(_pb_h  "${_gen_dir}/${_relbase}.pb.h")
        add_custom_command(
          OUTPUT "${_pb_cc}" "${_pb_h}"
          COMMAND "${_protoc}" ${_proto_ctx} "--cpp_out=${_gen_dir}" "${_proto}"
          DEPENDS "${_proto}"
          COMMENT "protoc ${module}/${_rel}"
          VERBATIM)
        list(APPEND _sources "${_pb_cc}")
      endforeach()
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
    if(_has_proto)
      target_include_directories("${_tgt}" PRIVATE "${_gen_dir}")
      if(_pb_dep_gendirs)
        target_include_directories("${_tgt}" PRIVATE ${_pb_dep_gendirs})
      endif()
      target_link_libraries("${_tgt}" PRIVATE ${_protobuf_target})
    endif()
    _module_deps_apply_default_options("${_tgt}" "${module}")
  elseif(IS_DIRECTORY "${_src}" OR _has_proto)
    add_library("${_tgt}" ${_sources})  # STATIC by default; SHARED if BUILD_SHARED_LIBS=ON
    if(IS_DIRECTORY "${_inc}")
      target_include_directories("${_tgt}" PUBLIC "$<BUILD_INTERFACE:${_inc}>")
    endif()
    if(_has_proto)
      # Generated .pb.h are public API; consumers also need protobuf headers and
      # libs, so expose both (external dependency, not a module-header leak).
      target_include_directories("${_tgt}" PUBLIC "$<BUILD_INTERFACE:${_gen_dir}>")
      if(_pb_dep_gendirs)
        # Headers imported from dependency modules are needed to compile this
        # module's own generated sources; keep them PRIVATE (consumers must
        # declare the imported module to see its generated headers).
        target_include_directories("${_tgt}" PRIVATE ${_pb_dep_gendirs})
      endif()
      target_link_libraries("${_tgt}" PUBLIC ${_protobuf_target})
      set_property(GLOBAL PROPERTY "MODULE_DEPS_PROTO_${_tgt}" "${_gen_dir}")
    endif()
    _module_deps_apply_default_options("${_tgt}" "${module}")
  else()
    add_library("${_tgt}" INTERFACE)
    target_include_directories("${_tgt}" INTERFACE "$<BUILD_INTERFACE:${_inc}>")
  endif()

  # Enforce: header dependencies are NOT transitive. A header-only module has no
  # translation unit of its own; a dependency it declared could only ever reach
  # consumers through its public headers, i.e. transitively. Reject that.
  if(NOT _is_exe AND NOT IS_DIRECTORY "${_src}" AND NOT _has_proto AND _deps)
    message(FATAL_ERROR
      "module_deps: header-only module '${module}' cannot declare dependencies "
      "('${_deps}'). Header include dependencies are not transitive. Give the "
      "module a src/ directory (so it becomes a compiled library), or move the "
      "shared headers into a compiled module.")
  endif()

  # Record for deferred linking / checks (namespaced registry).
  _module_deps_register_namespace("${MODULE_DEPS_NAMESPACE}" "${MODULE_DEPS_SOURCE_ROOT}")
  _module_deps_ns_key(_nskey "${MODULE_DEPS_NAMESPACE}")
  set_property(GLOBAL APPEND PROPERTY "MODULE_DEPS_MODULES_${_nskey}" "${module}")
  set_property(GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_tgt}" "${_deps}")
  set_property(GLOBAL PROPERTY "MODULE_DEPS_DIR_${_tgt}" "${_dir}")
  if(IS_DIRECTORY "${_inc}")
    set_property(GLOBAL PROPERTY "MODULE_DEPS_INC_${_tgt}" "${_inc}")
  endif()

  get_property(_scheduled GLOBAL PROPERTY MODULE_DEPS_FINALIZE_SCHEDULED)
  if(NOT _scheduled)
    set_property(GLOBAL PROPERTY MODULE_DEPS_FINALIZE_SCHEDULED TRUE)
    cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _module_deps_finalize)
  endif()
endfunction()

# -----------------------------------------------------------------------------
# module_deps_link(<module> <target> [<target> ...])
#   Attach external/imported targets (Threads::Threads, fmt::fmt, ...) to a
#   module. They are linked PRIVATE (not re-exported) just like module deps.
#   The module must already be declared with module_deps().
# -----------------------------------------------------------------------------
function(module_deps_link module)
  cmake_path(NORMAL_PATH module)
  _module_deps_target_lookup(_tgt "${module}")
  if(NOT TARGET "${_tgt}")
    message(FATAL_ERROR
      "module_deps_link: module '${module}' is not declared; call module_deps() first")
  endif()

  # Optional visibility keyword: module_deps_link(<mod> [PUBLIC|PRIVATE|INTERFACE] <t...>)
  set(_libs ${ARGN})
  set(_mode "")
  if(_libs)
    list(GET _libs 0 _first)
    if(_first STREQUAL "PUBLIC" OR _first STREQUAL "PRIVATE" OR _first STREQUAL "INTERFACE")
      set(_mode "${_first}")
      list(REMOVE_AT _libs 0)
    endif()
  endif()

  get_target_property(_ttype "${_tgt}" TYPE)
  if(_ttype STREQUAL "INTERFACE_LIBRARY")
    # header-only module: linkage can only be INTERFACE
    set(_mode "INTERFACE")
  elseif(NOT _mode)
    set(_mode "PRIVATE")
  endif()

  foreach(_lib IN LISTS _libs)
    if(NOT TARGET "${_lib}")
      message(FATAL_ERROR "module_deps_link: '${_lib}' is not a known target")
    endif()
    target_link_libraries("${_tgt}" ${_mode} "${_lib}")
  endforeach()
endfunction()

# --- internal: find the owning module of an absolute file path -----------------
function(_module_deps_find_owner out path)
  _module_deps_ns_key(_nk "${MODULE_DEPS_NAMESPACE}")
  get_property(_modules GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
  set(_best "")
  set(_bestlen -1)
  foreach(_m IN LISTS _modules)
    _module_deps_target_lookup(_t "${_m}")
    get_property(_dir GLOBAL PROPERTY "MODULE_DEPS_DIR_${_t}")
    if(NOT _dir)
      continue()
    endif()
    string(LENGTH "${_dir}" _len)
    if(_len GREATER _bestlen)
      string(FIND "${path}" "${_dir}/" _pos)
      if(_pos EQUAL 0)
        set(_best "${_m}")
        set(_bestlen "${_len}")
      endif()
    endif()
  endforeach()
  set(${out} "${_best}" PARENT_SCOPE)
endfunction()

# --- internal: test-only modules (ft/) are never installed or exported --------
function(_module_deps_is_test_only out tgt)
  if("${tgt}" STREQUAL "" OR "${tgt}" MATCHES ";")
    set(${out} FALSE PARENT_SCOPE)
    return()
  endif()
  get_target_property(_v "${tgt}" MODULE_DEPS_TEST_ONLY)
  if(_v STREQUAL "TRUE")
    set(${out} TRUE PARENT_SCOPE)
  else()
    set(${out} FALSE PARENT_SCOPE)
  endif()
endfunction()

function(_module_deps_filter_test_rows out rows)
  set(_kept "")
  foreach(_row IN LISTS rows)
    string(REPLACE "|" ";" _p "${_row}")
    list(LENGTH _p _n)
    if(_n LESS 3)
      continue()
    endif()
    list(GET _p 1 _m)
    if(_m MATCHES "^ft(/|$)")
      continue()
    endif()
    list(APPEND _kept "${_row}")
  endforeach()
  set(${out} "${_kept}" PARENT_SCOPE)
endfunction()

# --- internal: self-dependency + cycle detection -------------------------------
function(_module_deps_dfs node path out_cycle)
  _module_deps_target_lookup(_t "${node}")
  get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_t}")
  foreach(_d IN LISTS _deps)
    list(FIND path "${_d}" _idx)
    if(NOT _idx EQUAL -1)
      list(SUBLIST path ${_idx} -1 _suffix)
      list(APPEND _suffix "${_d}")
      string(REPLACE ";" " -> " _cyc "${_suffix}")
      set(${out_cycle} "${_cyc}" PARENT_SCOPE)
      return()
    endif()
    set(_newpath ${path})
    list(APPEND _newpath "${_d}")
    _module_deps_dfs("${_d}" "${_newpath}" _found)
    if(NOT _found STREQUAL "")
      set(${out_cycle} "${_found}" PARENT_SCOPE)
      return()
    endif()
  endforeach()
  set(${out_cycle} "" PARENT_SCOPE)
endfunction()

function(_module_deps_check_graph)
  get_property(_nslist GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
  foreach(_nk IN LISTS _nslist)
    get_property(_ns GLOBAL PROPERTY "MODULE_DEPS_NSNAME_${_nk}")
    set(MODULE_DEPS_NAMESPACE "${_ns}")
    get_property(_modules GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_m IN LISTS _modules)
      _module_deps_target_lookup(_t "${_m}")
      get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_t}")
      list(FIND _deps "${_m}" _self)
      if(NOT _self EQUAL -1)
        message(FATAL_ERROR "module_deps: module '${_m}' depends on itself")
      endif()
    endforeach()
    foreach(_start IN LISTS _modules)
      set(_path "${_start}")
      _module_deps_dfs("${_start}" "${_path}" _cycle)
      if(NOT _cycle STREQUAL "")
        message(FATAL_ERROR "module_deps: dependency cycle detected: ${_cycle}")
      endif()
    endforeach()
  endforeach()
endfunction()

# -----------------------------------------------------------------------------
# module_deps_check()
#   Configure-time static check of the visibility rules. It scans every file in
#   each module's inc/ and src/ for `#include` directives, resolves them against
#   the module's allowed include roots, and fails if an include lands in a module
#   that is neither the module itself nor one of its declared dependencies.
#
#   This closes the gap the compiler cannot: a relative include such as
#   `#include "../../other/inc/other/x.hpp"` bypasses include-path isolation, but
#   is caught here. Unknown/system headers are ignored. Opt-in: call it once after
#   all module_deps() declarations.
#
#   Options:
#     STRICT_PUBLIC_HEADERS  Also reject a module's public headers (under inc/)
#                            that include *any* other module's header, even a
#                            declared dependency: public headers must be fully
#                            self-contained so consumers never inherit a dep.
# -----------------------------------------------------------------------------
# --- include-scan cache -------------------------------------------------------
# Parsed raw #include tokens are cached per file, keyed by content path with
# mtime+size invalidation, persisted in the build dir across configures.
function(_module_deps_scan_cache_init)
  get_property(_loaded GLOBAL PROPERTY MODULE_DEPS_SC_LOADED)
  if(_loaded)
    return()
  endif()
  set_property(GLOBAL PROPERTY MODULE_DEPS_SC_LOADED TRUE)
  set_property(GLOBAL PROPERTY MODULE_DEPS_SC_HASHES "")
  set_property(GLOBAL PROPERTY MODULE_DEPS_SC_HITS 0)
  set_property(GLOBAL PROPERTY MODULE_DEPS_SC_MISSES 0)
  set(_cache "${CMAKE_BINARY_DIR}/module_deps_scan_cache.txt")
  if(EXISTS "${_cache}")
    file(STRINGS "${_cache}" _lines)
    foreach(_l IN LISTS _lines)
      string(FIND "${_l}" "|" _pos)
      if(_pos EQUAL -1)
        continue()
      endif()
      math(EXPR _sp "${_pos}+1")
      string(SUBSTRING "${_l}" 0 ${_pos} _sha)
      string(SUBSTRING "${_l}" ${_sp} -1 _val)
      set_property(GLOBAL PROPERTY "MODULE_DEPS_SC_${_sha}" "${_val}")
      set_property(GLOBAL APPEND PROPERTY MODULE_DEPS_SC_HASHES "${_sha}")
    endforeach()
  endif()
endfunction()

function(_module_deps_scan_cache_flush)
  get_property(_hashes GLOBAL PROPERTY MODULE_DEPS_SC_HASHES)
  set(_out "")
  foreach(_sha IN LISTS _hashes)
    get_property(_val GLOBAL PROPERTY "MODULE_DEPS_SC_${_sha}")
    if("${_val}" STREQUAL "")
      continue()
    endif()
    string(REPLACE "|" ";" _parts "${_val}")
    list(LENGTH _parts _pn)
    set(_path "")
    if(_pn GREATER 2)
      list(GET _parts 2 _path)
    endif()
    # Drop entries whose source file no longer exists.
    if(NOT "${_path}" STREQUAL "" AND NOT EXISTS "${_path}")
      continue()
    endif()
    string(APPEND _out "${_sha}|${_val}\n")
  endforeach()
  file(WRITE "${CMAKE_BINARY_DIR}/module_deps_scan_cache.txt" "${_out}")
endfunction()

# Return the cached/parsed include tokens ("q:<header>" or "a:<header>") of one file.
function(_module_deps_scan_file file out_tokens)
  _module_deps_scan_cache_init()
  string(SHA1 _sha "${file}")
  file(TIMESTAMP "${file}" _mt "%Y%m%d%H%M%S" UTC)
  file(SIZE "${file}" _sz)
  get_property(_val GLOBAL PROPERTY "MODULE_DEPS_SC_${_sha}")
  if(NOT "${_val}" STREQUAL "")
    string(REPLACE "|" ";" _parts "${_val}")
    list(LENGTH _parts _pn)
    if(_pn GREATER 3)
      list(GET _parts 0 _cmt)
      list(GET _parts 1 _csz)
      if(_cmt STREQUAL _mt AND _csz STREQUAL _sz)
        list(GET _parts 3 _tokstr)
        string(REPLACE "\t" ";" _toks "${_tokstr}")
        get_property(_h GLOBAL PROPERTY MODULE_DEPS_SC_HITS)
        math(EXPR _h "${_h}+1")
        set_property(GLOBAL PROPERTY MODULE_DEPS_SC_HITS "${_h}")
        set(${out_tokens} "${_toks}" PARENT_SCOPE)
        return()
      endif()
    endif()
  endif()

  set(_toks "")
  file(STRINGS "${file}" _lines)
  foreach(_line IN LISTS _lines)
    if(_line MATCHES "^[ \t]*#[ \t]*include[ \t]*\"([^\"]+)\"")
      list(APPEND _toks "q:${CMAKE_MATCH_1}")
    elseif(_line MATCHES "^[ \t]*#[ \t]*include[ \t]*<([^>]+)>")
      list(APPEND _toks "a:${CMAKE_MATCH_1}")
    elseif(_line MATCHES "^[ \t]*#[ \t]*include[ \t]+[^<\" \t].*")
      list(APPEND _toks "m:${_line}")
    endif()
  endforeach()
  if(_toks)
    list(REMOVE_DUPLICATES _toks)
  endif()
  string(REPLACE ";" "\t" _tokstr "${_toks}")
  set_property(GLOBAL PROPERTY "MODULE_DEPS_SC_${_sha}" "${_mt}|${_sz}|${file}|${_tokstr}")
  get_property(_hs GLOBAL PROPERTY MODULE_DEPS_SC_HASHES)
  list(FIND _hs "${_sha}" _idx)
  if(_idx EQUAL -1)
    set_property(GLOBAL APPEND PROPERTY MODULE_DEPS_SC_HASHES "${_sha}")
  endif()
  get_property(_m GLOBAL PROPERTY MODULE_DEPS_SC_MISSES)
  math(EXPR _m "${_m}+1")
  set_property(GLOBAL PROPERTY MODULE_DEPS_SC_MISSES "${_m}")
  set(${out_tokens} "${_toks}" PARENT_SCOPE)
endfunction()

# --- internal: scan one module's includes -------------------------------------
# Returns:
#   out_edges       list of "from_module|to_module|header|file" for every resolved
#                   include that lands in another module
#   out_violations  list of human-readable rule violations
function(_module_deps_scan_includes module strict_public out_edges out_violations)
  _module_deps_target_lookup(_tgt "${module}")
  get_property(_dir GLOBAL PROPERTY "MODULE_DEPS_DIR_${_tgt}")
  get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_tgt}")

  # Include roots used by this module's own files:
  #   own inc + own PRIVATE_INCLUDE/INTERNAL_INCLUDE/GENERATED_INCLUDE
  #   plus each direct dependency's public inc, generated and internal roots.
  set(_roots "")
  get_property(_own_inc GLOBAL PROPERTY "MODULE_DEPS_INC_${_tgt}")
  if(_own_inc)
    list(APPEND _roots "${_own_inc}")
  endif()
  set(_own_private_roots "")
  foreach(_prop IN ITEMS MODULE_DEPS_PRIVATE_INCS MODULE_DEPS_INTERNAL_INCS MODULE_DEPS_GENERATED_INCS)
    get_property(_vals GLOBAL PROPERTY "${_prop}_${_tgt}")
    foreach(_v IN LISTS _vals)
      list(APPEND _roots "${_v}")
      if(_prop MATCHES "PRIVATE|INTERNAL")
        list(APPEND _own_private_roots "${_v}")
      endif()
    endforeach()
  endforeach()
  foreach(_dep IN LISTS _deps)
    _module_deps_target_lookup(_dtgt "${_dep}")
    get_property(_dinc GLOBAL PROPERTY "MODULE_DEPS_INC_${_dtgt}")
    if(_dinc)
      list(APPEND _roots "${_dinc}")
    endif()
    foreach(_prop IN ITEMS MODULE_DEPS_GENERATED_INCS MODULE_DEPS_INTERNAL_INCS)
      get_property(_vals GLOBAL PROPERTY "${_prop}_${_dtgt}")
      foreach(_v IN LISTS _vals)
        list(APPEND _roots "${_v}")
      endforeach()
    endforeach()
  endforeach()

  set(_arch "${MODULE_DEPS_TARGET_ARCH}")
  if(_arch STREQUAL "")
    set(_arch "${CMAKE_SYSTEM_PROCESSOR}")
  endif()

  set(_scan_dirs "")
  foreach(_sub inc src)
    if(IS_DIRECTORY "${_dir}/${_sub}")
      list(APPEND _scan_dirs "${_dir}/${_sub}")
    endif()
  endforeach()
  foreach(_prop IN ITEMS MODULE_DEPS_PRIVATE_INCS MODULE_DEPS_INTERNAL_INCS)
    get_property(_vals GLOBAL PROPERTY "${_prop}_${_tgt}")
    foreach(_v IN LISTS _vals)
      if(IS_DIRECTORY "${_v}")
        list(APPEND _scan_dirs "${_v}")
      endif()
    endforeach()
  endforeach()
  if(_scan_dirs)
    list(REMOVE_DUPLICATES _scan_dirs)
  endif()

  set(_files "")
  foreach(_scan_dir IN LISTS _scan_dirs)
    file(GLOB_RECURSE _found CONFIGURE_DEPENDS "${_scan_dir}/*")
    foreach(_f IN LISTS _found)
      if(IS_DIRECTORY "${_f}")
        continue()
      endif()
      string(FIND "${_f}" "${_dir}/src/arch/" _apos)
      if(_apos EQUAL 0)
        file(RELATIVE_PATH _ar "${_dir}/src/arch" "${_f}")
        string(FIND "${_ar}" "/" _aslash)
        if(_aslash GREATER -1)
          string(SUBSTRING "${_ar}" 0 ${_aslash} _ad)
        else()
          set(_ad "")
        endif()
        if(NOT _ad STREQUAL "common" AND NOT _ad STREQUAL "${_arch}")
          continue()
        endif()
      endif()
      get_filename_component(_ext "${_f}" EXT)
      if(_ext MATCHES "^\\.(h|hh|hpp|hxx|inl|ipp|tpp|c|cc|cpp|cxx)$")
        list(APPEND _files "${_f}")
      endif()
    endforeach()
  endforeach()

  set(_edges "")
  set(_viol "")
  foreach(_file IN LISTS _files)
    _module_deps_scan_file("${_file}" _tokens)
    get_filename_component(_file_dir "${_file}" DIRECTORY)
    foreach(_tok IN LISTS _tokens)
      string(FIND "${_tok}" ":" _cp)
      string(SUBSTRING "${_tok}" 0 ${_cp} _kind)
      math(EXPR _ds "${_cp}+1")
      string(SUBSTRING "${_tok}" ${_ds} -1 _hdr)
      if(_kind STREQUAL "m")
        string(SHA1 _wkey "${_file}|${_hdr}")
        get_property(_seen GLOBAL PROPERTY "MODULE_DEPS_WARN_${_wkey}")
        if(NOT _seen)
          set_property(GLOBAL PROPERTY "MODULE_DEPS_WARN_${_wkey}" TRUE)
          message(WARNING "module_deps: cannot analyze computed #include in '${_file}': ${_hdr}")
        endif()
        continue()
      endif()
      if(_kind STREQUAL "q")
        set(_quoted TRUE)
      else()
        set(_quoted FALSE)
      endif()

      set(_resolved "")
      if(_quoted)
        cmake_path(ABSOLUTE_PATH _hdr BASE_DIRECTORY "${_file_dir}" NORMALIZE
                   OUTPUT_VARIABLE _cand)
        if(EXISTS "${_cand}")
          set(_resolved "${_cand}")
        endif()
      endif()
      if(NOT _resolved)
        foreach(_root IN LISTS _roots)
          cmake_path(ABSOLUTE_PATH _hdr BASE_DIRECTORY "${_root}" NORMALIZE
                     OUTPUT_VARIABLE _cand)
          if(EXISTS "${_cand}")
            set(_resolved "${_cand}")
            break()
          endif()
        endforeach()
      endif()
      if(NOT _resolved)
        continue()  # system / unknown header: nothing to verify
      endif()

      _module_deps_find_owner(_owner "${_resolved}")
      if(_owner STREQUAL "")
        continue()
      endif()

      string(FIND "${_file}" "${_dir}/inc/" _pubpos)

      # strict: a public header must not pull in its own module's src/,
      # PRIVATE_INCLUDE or INTERNAL_INCLUDE headers (they are not public API).
      set(_nonpublic_hit FALSE)
      string(FIND "${_resolved}" "${_dir}/src/" _srcpos)
      if(_srcpos EQUAL 0)
        set(_nonpublic_hit TRUE)
      endif()
      foreach(_pr IN LISTS _own_private_roots)
        string(FIND "${_resolved}" "${_pr}/" _ppos)
        if(_ppos EQUAL 0)
          set(_nonpublic_hit TRUE)
          break()
        endif()
      endforeach()
      if(strict_public AND _pubpos EQUAL 0 AND _nonpublic_hit)
        list(APPEND _viol
          "module '${module}' public header '${_file}' includes private header '${_hdr}' from a non-public include root (public headers must not include src/private/internal headers)")
        continue()
      endif()

      if(_owner STREQUAL "${module}")
        continue()
      endif()

      list(APPEND _edges "${module}|${_owner}|${_hdr}|${_file}")

      if(strict_public AND _pubpos EQUAL 0)
        list(APPEND _viol
          "module '${module}' public header '${_file}' includes '${_hdr}' -> module '${_owner}' (public headers must be self-contained)")
        continue()
      endif()

      list(FIND _deps "${_owner}" _di)
      if(_di EQUAL -1)
        list(APPEND _viol
          "module '${module}' file '${_file}' includes '${_hdr}' -> module '${_owner}' (not a declared dependency)")
      endif()
    endforeach()
  endforeach()

  set(${out_edges} "${_edges}" PARENT_SCOPE)
  set(${out_violations} "${_viol}" PARENT_SCOPE)
endfunction()

function(module_deps_check)
  set(_strict_public FALSE)
  if("STRICT_PUBLIC_HEADERS" IN_LIST ARGN)
    set(_strict_public TRUE)
  endif()

  get_property(_nslist GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
  if(NOT _nslist)
    return()
  endif()

  _module_deps_scan_cache_init()
  set(_errors "")
  foreach(_nk IN LISTS _nslist)
    get_property(_ns GLOBAL PROPERTY "MODULE_DEPS_NSNAME_${_nk}")
    set(MODULE_DEPS_NAMESPACE "${_ns}")
    get_property(_modules GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_module IN LISTS _modules)
      _module_deps_scan_includes("${_module}" "${_strict_public}" _edges _viol)
      list(APPEND _errors ${_viol})
    endforeach()
    set_property(GLOBAL PROPERTY "MODULE_DEPS_CHECKED_${_nk}" TRUE)
  endforeach()

  if(_errors)
    string(REPLACE ";" "\n  - " _joined "${_errors}")
    message(FATAL_ERROR "module_deps_check failed:\n  - ${_joined}")
  endif()
  _module_deps_scan_cache_flush()
  get_property(_hits GLOBAL PROPERTY MODULE_DEPS_SC_HITS)
  get_property(_miss GLOBAL PROPERTY MODULE_DEPS_SC_MISSES)
  message(STATUS "module_deps: include scan cache: ${_hits} hits, ${_miss} misses")
endfunction()

# -----------------------------------------------------------------------------
# module_deps_install()
#   Add install + export rules for all declared modules, packaged as a CMake
#   package so downstream projects can `find_package(<PROJECT_NAME> CONFIG)` and
#   link the namespaced targets `<PROJECT_NAME>::<target>`.
#
#   Installs:
#     * library targets into CMAKE_INSTALL_LIBDIR, executables into CMAKE_INSTALL_BINDIR
#     * each module's inc/ contents into a per-module root
#       CMAKE_INSTALL_INCLUDEDIR/<target> (preserves non-transitive isolation)
#     * <PROJECT_NAME>Targets.cmake (export set), <PROJECT_NAME>Config.cmake and
#       <PROJECT_NAME>ConfigVersion.cmake into lib/cmake/<PROJECT_NAME>
#
#   Requirements propagated by static modules (PRIVATE deps) become
#   $<LINK_ONLY:...> references between namespaced targets, so linking one
#   imported module also links its internal dependencies. External targets added
#   with module_deps_link() are referenced by name in the exported interface;
#   downstream must provide them (e.g. via find_package) as usual.
# -----------------------------------------------------------------------------
function(module_deps_install)
  include(GNUInstallDirs)
  include(CMakePackageConfigHelpers)

  cmake_parse_arguments(_MDI "" "NAMESPACE;PACKAGE" "FIND_DEPENDENCIES" ${ARGN})

  if(_MDI_NAMESPACE)
    set(_ns "${_MDI_NAMESPACE}")
  else()
    set(_ns "${MODULE_DEPS_NAMESPACE}")
  endif()
  set(MODULE_DEPS_NAMESPACE "${_ns}")

  _module_deps_ns_key(_nk "${_ns}")
  get_property(_modules GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
  if(NOT _modules)
    return()
  endif()

  if(_MDI_PACKAGE)
    set(_pkg "${_MDI_PACKAGE}")
  elseif(NOT PROJECT_NAME STREQUAL "")
    set(_pkg "${PROJECT_NAME}")
  else()
    message(FATAL_ERROR "module_deps_install: PROJECT_NAME is empty; call project() first or pass PACKAGE <name>")
  endif()
  set(_export "${_pkg}Targets")
  set(_namespace "${_pkg}::")
  set(_cmakedir "${CMAKE_INSTALL_LIBDIR}/cmake/${_pkg}")

  set(_find_deps ${_MDI_FIND_DEPENDENCIES})

  # Any module using protobuf exposes protobuf::libprotobuf in its exported
  # interface, so downstream must find the SAME protobuf package we used.
  get_property(_needs_proto GLOBAL PROPERTY MODULE_DEPS_NEEDS_PROTOBUF)
  if(_needs_proto)
    get_property(_pbpkg GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_PACKAGE)
    if(NOT _pbpkg)
      set(_pbpkg "Protobuf")
    endif()
    get_property(_pcfg GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_PACKAGE_CONFIG)
    if(_pcfg)
      # Config package (e.g. lowercase 'protobuf') carries abseil deps.
      list(APPEND _find_deps "${_pbpkg} CONFIG")
    else()
      list(APPEND _find_deps "${_pbpkg}")
    endif()
  endif()
  if(_find_deps)
    list(REMOVE_DUPLICATES _find_deps)
  endif()

  foreach(_module IN LISTS _modules)
    _module_deps_target_lookup(_tgt "${_module}")
    if(NOT TARGET "${_tgt}")
      continue()
    endif()
    _module_deps_is_test_only(_test_only "${_tgt}")
    if(_test_only)
      continue()
    endif()
    get_target_property(_type "${_tgt}" TYPE)
    get_property(_inc GLOBAL PROPERTY "MODULE_DEPS_INC_${_tgt}")

    if(_type STREQUAL "EXECUTABLE")
      install(TARGETS "${_tgt}" RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}")
      continue()
    endif()

    get_property(_gendir GLOBAL PROPERTY "MODULE_DEPS_PROTO_${_tgt}")
    get_property(_genincs GLOBAL PROPERTY "MODULE_DEPS_GENERATED_INCS_${_tgt}")
    if(_inc OR _gendir OR _genincs)
      # Per-module include root: keeps headers isolated after install, so an
      # imported module exposes only its own headers (its deps stay LINK_ONLY,
      # i.e. not include-propagated) -- non-transitivity survives install.
      set(_incdest "${CMAKE_INSTALL_INCLUDEDIR}/${_tgt}")
      if(_inc)
        install(DIRECTORY "${_inc}/" DESTINATION "${_incdest}")
      endif()
      if(_gendir)
        install(DIRECTORY "${_gendir}/" DESTINATION "${_incdest}"
          FILES_MATCHING PATTERN "*.pb.h")
      endif()
      foreach(_gd IN LISTS _genincs)
        if(IS_DIRECTORY "${_gd}")
          install(DIRECTORY "${_gd}/" DESTINATION "${_incdest}"
            FILES_MATCHING
            PATTERN "*.h" PATTERN "*.hh" PATTERN "*.hpp" PATTERN "*.hxx"
            PATTERN "*.inl" PATTERN "*.ipp" PATTERN "*.tpp")
        endif()
      endforeach()
      install(TARGETS "${_tgt}" EXPORT "${_export}"
        ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
        LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
        RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
        INCLUDES DESTINATION "${_incdest}")
    else()
      install(TARGETS "${_tgt}" EXPORT "${_export}"
        ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
        LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
        RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}")
    endif()
  endforeach()

  install(EXPORT "${_export}" NAMESPACE "${_namespace}"
    DESTINATION "${_cmakedir}" FILE "${_export}.cmake")

  set(_version "${PROJECT_VERSION}")
  if(_version STREQUAL "")
    set(_version "0.0.0")
  endif()

  set(_config_in "${CMAKE_CURRENT_BINARY_DIR}/${_pkg}Config.cmake.in")
  set(_config_body "@PACKAGE_INIT@\n\n")
  if(_find_deps)
    string(APPEND _config_body "include(CMakeFindDependencyMacro)\n")
    foreach(_p IN LISTS _find_deps)
      string(APPEND _config_body "find_dependency(${_p})\n")
    endforeach()
    string(APPEND _config_body "\n")
  endif()
  string(APPEND _config_body "include(\"\${CMAKE_CURRENT_LIST_DIR}/${_export}.cmake\")\n")
  file(WRITE "${_config_in}" "${_config_body}")
  configure_package_config_file("${_config_in}"
    "${CMAKE_CURRENT_BINARY_DIR}/${_pkg}Config.cmake"
    INSTALL_DESTINATION "${_cmakedir}")
  write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/${_pkg}ConfigVersion.cmake"
    VERSION "${_version}" COMPATIBILITY SameMajorVersion)

  install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/${_pkg}Config.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/${_pkg}ConfigVersion.cmake"
    DESTINATION "${_cmakedir}")
endfunction()

# -----------------------------------------------------------------------------
# module_deps_test(<module>)
#   Build <module>/test/*.cpp as an executable linked against the module and
#   GTest::gtest_main, and register it with CTest. Requires GTest (find_package
#   is performed on demand).
# -----------------------------------------------------------------------------
function(module_deps_test module)
  cmake_path(NORMAL_PATH module)
  _module_deps_target_lookup(_tgt "${module}")
  if(NOT TARGET "${_tgt}")
    message(FATAL_ERROR "module_deps_test: module '${module}' is not declared")
  endif()
  _module_deps_module_dir(_dir "${module}")
  if(NOT IS_DIRECTORY "${_dir}/test")
    message(FATAL_ERROR "module_deps_test: '${module}' has no test/ directory")
  endif()
  file(GLOB_RECURSE _tests CONFIGURE_DEPENDS "${_dir}/test/*.cpp")
  if(NOT _tests)
    message(FATAL_ERROR "module_deps_test: '${module}/test' has no sources")
  endif()
  if(NOT TARGET GTest::gtest_main)
    find_package(GTest REQUIRED)
  endif()
  set(_ttgt "${_tgt}_test")
  if(TARGET "${_ttgt}")
    message(FATAL_ERROR "module_deps_test: target '${_ttgt}' already exists")
  endif()
  add_executable("${_ttgt}" ${_tests})
  _module_deps_apply_default_options("${_ttgt}" "${module}")
  target_link_libraries("${_ttgt}" PRIVATE "${_tgt}" GTest::gtest_main)
  add_test(NAME "${_ttgt}" COMMAND "${_ttgt}")
endfunction()

# -----------------------------------------------------------------------------
# module_deps_ft(<ft-module> [deps...] [TIMEOUT <sec>] [WORKING_DIRECTORY <dir>])
#   Declare a functional-test module under ft/. It must contain src/main.cpp
#   (GTest bootstrap). Builds a normal module executable, links GTest::gtest,
#   registers every TEST with CTest under the "ft;functional" labels, and marks
#   the target test-only so module_deps_install()/graph export skip it.
# -----------------------------------------------------------------------------
function(module_deps_ft module)
  cmake_path(NORMAL_PATH module)
  if(NOT module MATCHES "^ft(/|$)")
    message(FATAL_ERROR "module_deps_ft: '${module}' must live under ft/")
  endif()

  set(_deps "")
  set(_timeout "60")
  set(_workdir "")
  set(_labels "ft")
  set(_mode "")
  foreach(_a IN LISTS ARGN)
    if(_a STREQUAL "TIMEOUT")
      set(_mode "TIMEOUT")
    elseif(_a STREQUAL "WORKING_DIRECTORY")
      set(_mode "WORKDIR")
    elseif(_a STREQUAL "LABELS")
      set(_mode "LABELS")
    elseif(_mode STREQUAL "TIMEOUT")
      set(_timeout "${_a}")
      set(_mode "")
    elseif(_mode STREQUAL "WORKDIR")
      set(_workdir "${_a}")
      set(_mode "")
    elseif(_mode STREQUAL "LABELS")
      set(_labels "${_a}")
      set(_mode "")
    else()
      list(APPEND _deps "${_a}")
    endif()
  endforeach()

  _module_deps_module_dir(_dir "${module}")
  if(NOT IS_DIRECTORY "${_dir}/src")
    message(FATAL_ERROR "module_deps_ft: '${module}' has no src/ directory")
  endif()
  file(GLOB _main_sources
    "${_dir}/src/main.cpp" "${_dir}/src/main.cc" "${_dir}/src/main.cxx"
    "${_dir}/src/main.c")
  if(NOT _main_sources)
    message(FATAL_ERROR
      "module_deps_ft: '${module}/src' needs a GTest main.cpp (InitGoogleTest + RUN_ALL_TESTS)")
  endif()

  # normal module declaration: this gives us dependency visibility, layer and
  # include checks, and makes the target an executable because of src/main.*
  module_deps("${module}" ${_deps})

  _module_deps_target_lookup(_tgt "${module}")
  get_target_property(_ttype "${_tgt}" TYPE)
  if(NOT _ttype STREQUAL "EXECUTABLE")
    message(FATAL_ERROR "module_deps_ft: '${module}' did not produce an executable")
  endif()

  if(NOT TARGET GTest::gtest)
    find_package(GTest REQUIRED)
  endif()
  module_deps_link("${module}" PRIVATE GTest::gtest)
  set_property(TARGET "${_tgt}" PROPERTY MODULE_DEPS_TEST_ONLY TRUE)

  if(NOT COMMAND gtest_discover_tests)
    include(GoogleTest)
  endif()
  set(_gtargs
    TEST_PREFIX "${_tgt}."
    DISCOVERY_MODE PRE_TEST
    PROPERTIES LABELS "${_labels}" TIMEOUT "${_timeout}")
  if(_workdir)
    list(APPEND _gtargs WORKING_DIRECTORY "${_workdir}")
  endif()
  gtest_discover_tests("${_tgt}" ${_gtargs})
endfunction()

# -----------------------------------------------------------------------------
# module_deps_bench(<module>)
#   Build <module>/bench/*.cpp as an executable linked against the module and
#   benchmark::benchmark. Not registered with CTest.
# -----------------------------------------------------------------------------
function(module_deps_bench module)
  cmake_path(NORMAL_PATH module)
  _module_deps_target_lookup(_tgt "${module}")
  if(NOT TARGET "${_tgt}")
    message(FATAL_ERROR "module_deps_bench: module '${module}' is not declared")
  endif()
  _module_deps_module_dir(_dir "${module}")
  if(NOT IS_DIRECTORY "${_dir}/bench")
    message(FATAL_ERROR "module_deps_bench: '${module}' has no bench/ directory")
  endif()
  file(GLOB_RECURSE _benches CONFIGURE_DEPENDS "${_dir}/bench/*.cpp")
  if(NOT _benches)
    message(FATAL_ERROR "module_deps_bench: '${module}/bench' has no sources")
  endif()
  if(NOT TARGET benchmark::benchmark)
    find_package(benchmark REQUIRED)
  endif()
  set(_btgt "${_tgt}_bench")
  if(TARGET "${_btgt}")
    message(FATAL_ERROR "module_deps_bench: target '${_btgt}' already exists")
  endif()
  add_executable("${_btgt}" ${_benches})
  _module_deps_apply_default_options("${_btgt}" "${module}")
  target_link_libraries("${_btgt}" PRIVATE "${_tgt}" benchmark::benchmark)
  # A benchmark is compiled as an internal consumer of the module, so it needs
  # the same direct dependency include roots as the module itself.
  get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_tgt}")
  foreach(_dep IN LISTS _deps)
    _module_deps_target_lookup(_dtgt "${_dep}")
    target_link_libraries("${_btgt}" PRIVATE "${_dtgt}")
    get_property(_dint GLOBAL PROPERTY "MODULE_DEPS_INTERNAL_INCS_${_dtgt}")
    if(_dint)
      target_include_directories("${_btgt}" PRIVATE ${_dint})
    endif()
  endforeach()
endfunction()

# -----------------------------------------------------------------------------
# module_deps_export_graph(<file>)
#   Write the declared module graph as JSON: { "modules": [ { "module",
#   "target", "dependencies": [...] }, ... ] }. Useful for CI / visualization.
# -----------------------------------------------------------------------------
function(module_deps_export_graph outfile)
  # args: [FORMAT json|dot|mermaid] [NAMESPACE <ns>]
  set(_format "JSON")
  set(_nsarg "")
  set(_rest ${ARGN})
  list(FIND _rest "NAMESPACE" _nsi)
  if(NOT _nsi EQUAL -1)
    math(EXPR _nsv "${_nsi}+1")
    list(GET _rest ${_nsv} _nsarg)
    list(REMOVE_AT _rest ${_nsv})
    list(REMOVE_AT _rest ${_nsi})
  endif()
  if(_rest)
    string(TOUPPER "${_rest}" _fmt)
    if(_fmt MATCHES "^JSON$")
      set(_format "JSON")
    elseif(_fmt MATCHES "^DOT$")
      set(_format "DOT")
    elseif(_fmt MATCHES "^MERMAID$")
      set(_format "MERMAID")
    else()
      message(FATAL_ERROR "module_deps_export_graph: format '${_rest}' not one of json|dot|mermaid")
    endif()
  endif()

  # Build ordered rows "namespace|module|target". Explicit NAMESPACE wins; else
  # the current namespace if set; else all namespaces (combined export).
  set(_rows "")
  if(NOT "${_nsarg}" STREQUAL "")
    set(_sel "${_nsarg}")
    _module_deps_ns_key(_nk "${_sel}")
    set(MODULE_DEPS_NAMESPACE "${_sel}")
    get_property(_mods GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_m IN LISTS _mods)
      _module_deps_target_lookup(_t "${_m}")
      list(APPEND _rows "${_sel}|${_m}|${_t}")
    endforeach()
  elseif(NOT "${MODULE_DEPS_NAMESPACE}" STREQUAL "")
    set(_sel "${MODULE_DEPS_NAMESPACE}")
    _module_deps_ns_key(_nk "${_sel}")
    get_property(_mods GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_m IN LISTS _mods)
      _module_deps_target_lookup(_t "${_m}")
      list(APPEND _rows "${_sel}|${_m}|${_t}")
    endforeach()
  else()
    get_property(_keys GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
    foreach(_k IN LISTS _keys)
      get_property(_sel GLOBAL PROPERTY "MODULE_DEPS_NSNAME_${_k}")
      set(MODULE_DEPS_NAMESPACE "${_sel}")
      get_property(_mods GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_k}")
      foreach(_m IN LISTS _mods)
        _module_deps_target_lookup(_t "${_m}")
        list(APPEND _rows "${_sel}|${_m}|${_t}")
      endforeach()
    endforeach()
  endif()

  _module_deps_filter_test_rows(_rows "${_rows}")
  set(_out "")
  if(_format STREQUAL "JSON")
    set(_out "{\n  \"modules\": [")
    set(_first TRUE)
    foreach(_row IN LISTS _rows)
      string(REPLACE "|" ";" _r "${_row}")
      list(GET _r 0 _ns)
      list(GET _r 1 _m)
      list(GET _r 2 _t)
      get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_t}")
      if(_first)
        set(_first FALSE)
      else()
        string(APPEND _out ",")
      endif()
      string(APPEND _out "\n    {\"module\": \"${_m}\", \"target\": \"${_t}\", \"dependencies\": [")
      set(_fd TRUE)
      foreach(_d IN LISTS _deps)
        if(_fd)
          set(_fd FALSE)
        else()
          string(APPEND _out ", ")
        endif()
        string(APPEND _out "\"${_d}\"")
      endforeach()
      string(APPEND _out "]")
      if(NOT "${_ns}" STREQUAL "")
        string(APPEND _out ", \"namespace\": \"${_ns}\"")
      endif()
      string(APPEND _out "}")
    endforeach()
    if(NOT _first)
      string(APPEND _out "\n  ")
    endif()
    string(APPEND _out "]\n}\n")

  elseif(_format STREQUAL "DOT")
    set(_out "digraph module_deps {\n  rankdir=LR;\n  node [shape=box];\n")
    foreach(_row IN LISTS _rows)
      string(REPLACE "|" ";" _r "${_row}")
      list(GET _r 0 _ns)
      list(GET _r 1 _m)
      list(GET _r 2 _t)
      if("${_ns}" STREQUAL "")
        string(APPEND _out "  \"${_m}\";\n")
      else()
        string(APPEND _out "  \"${_t}\" [label=\"${_ns}::${_m}\"];\n")
      endif()
    endforeach()
    foreach(_row IN LISTS _rows)
      string(REPLACE "|" ";" _r "${_row}")
      list(GET _r 0 _ns)
      list(GET _r 1 _m)
      list(GET _r 2 _t)
      get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_t}")
      set(MODULE_DEPS_NAMESPACE "${_ns}")
      foreach(_d IN LISTS _deps)
        if("${_ns}" STREQUAL "")
          string(APPEND _out "  \"${_m}\" -> \"${_d}\";\n")
        else()
          _module_deps_target_lookup(_dt "${_d}")
          string(APPEND _out "  \"${_t}\" -> \"${_dt}\";\n")
        endif()
      endforeach()
    endforeach()
    string(APPEND _out "}\n")

  else() # MERMAID
    set(_out "graph LR\n")
    foreach(_row IN LISTS _rows)
      string(REPLACE "|" ";" _r "${_row}")
      list(GET _r 0 _ns)
      list(GET _r 1 _m)
      list(GET _r 2 _t)
      if("${_ns}" STREQUAL "")
        string(APPEND _out "  ${_t}[\"${_m}\"]\n")
      else()
        string(APPEND _out "  ${_t}[\"${_ns}::${_m}\"]\n")
      endif()
    endforeach()
    foreach(_row IN LISTS _rows)
      string(REPLACE "|" ";" _r "${_row}")
      list(GET _r 0 _ns)
      list(GET _r 1 _m)
      list(GET _r 2 _t)
      get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_t}")
      set(MODULE_DEPS_NAMESPACE "${_ns}")
      foreach(_d IN LISTS _deps)
        _module_deps_target_lookup(_dt "${_d}")
        string(APPEND _out "  ${_t} --> ${_dt}\n")
      endforeach()
    endforeach()
  endif()

  file(WRITE "${outfile}" "${_out}")
  get_filename_component(_abs "${outfile}" ABSOLUTE)
  message(STATUS "module_deps: dependency graph (${_format}) written to ${_abs}")
endfunction()

# -----------------------------------------------------------------------------
# module_deps_options(<module>
#     [DEFINITIONS <def>...] [CXX_DEFINITIONS <def>...] [C_DEFINITIONS <def>...]
#     [COMPILE_OPTIONS <opt>...] [CXX_COMPILE_OPTIONS <opt>...] [C_COMPILE_OPTIONS <opt>...]
#     [LINK_OPTIONS <opt>...] [LINK_DIRS <dir>...]
#     [PRIVATE_INCLUDE <dir>...] [INTERNAL_INCLUDE <dir>...]
#     [GENERATED_INCLUDE <dir>...])
#   Per-module build configuration:
#     - DEFINITIONS       -> target_compile_definitions PRIVATE
#     - CXX_DEFINITIONS   -> target_compile_definitions PRIVATE, only for C++ sources
#     - C_DEFINITIONS     -> target_compile_definitions PRIVATE, only for C sources
#     - COMPILE_OPTIONS   -> target_compile_options PRIVATE
#     - CXX_COMPILE_OPTIONS -> target_compile_options PRIVATE, only for C++ sources
#     - C_COMPILE_OPTIONS -> target_compile_options PRIVATE, only for C sources
#     - LINK_OPTIONS      -> target_link_options PUBLIC (so the final link sees them)
#     - LINK_DIRS         -> target_link_directories PUBLIC as $<BUILD_INTERFACE:> (relative to source root; not exported)
#     - PRIVATE_INCLUDE   -> only this module's compilation; never propagated
#     - INTERNAL_INCLUDE   -> this module + direct dependents; not exported
#     - GENERATED_INCLUDE -> generated headers; this module + direct dependents;
#                            build-interface only (not installed automatically)
#   Relative include dirs are relative to the module directory; absolute dirs
#   (typically ${CMAKE_CURRENT_BINARY_DIR}/...) are used as-is.
#   Generator expressions ($<CONFIG:...>) are allowed in any option list.
#
#   IMPORTANT: INCLUDE_DIRS is still a hard error. Public include roots stay
#   fixed to inc/ plus declared dependencies; the three include options above
#   are the only controlled extension points. Header-only modules can use
#   GENERATED_INCLUDE (INTERFACE), but not PRIVATE_INCLUDE/INTERNAL_INCLUDE.
# -----------------------------------------------------------------------------
function(_module_deps_abs_paths out)
  if(DEFINED MODULE_DEPS_SOURCE_ROOT AND NOT "${MODULE_DEPS_SOURCE_ROOT}" STREQUAL "")
    set(_root "${MODULE_DEPS_SOURCE_ROOT}")
  else()
    get_property(_root GLOBAL PROPERTY MODULE_DEPS_SOURCE_ROOT)
  endif()
  set(_res "")
  foreach(_d IN LISTS ARGN)
    if(IS_ABSOLUTE "${_d}")
      set(_dd "${_d}")
    else()
      set(_dd "${_root}/${_d}")
    endif()
    cmake_path(NORMAL_PATH _dd)
    list(APPEND _res "${_dd}")
  endforeach()
  set(${out} "${_res}" PARENT_SCOPE)
endfunction()

function(_module_deps_module_paths out module)
  _module_deps_module_dir(_dir "${module}")
  set(_res "")
  foreach(_d IN LISTS ARGN)
    if(IS_ABSOLUTE "${_d}")
      set(_dd "${_d}")
    else()
      set(_dd "${_dir}/${_d}")
    endif()
    cmake_path(NORMAL_PATH _dd)
    list(APPEND _res "${_dd}")
  endforeach()
  set(${out} "${_res}" PARENT_SCOPE)
endfunction()

# Append include roots to a per-target global property.
function(_module_deps_add_include_property tgt prop)
  get_property(_cur GLOBAL PROPERTY "${prop}_${tgt}")
  foreach(_d IN LISTS ARGN)
    list(APPEND _cur "${_d}")
  endforeach()
  if(_cur)
    list(REMOVE_DUPLICATES _cur)
  endif()
  set_property(GLOBAL PROPERTY "${prop}_${tgt}" "${_cur}")
endfunction()

# Append values to a global property list, removing duplicates.
function(_module_deps_default_append prop)
  get_property(_cur GLOBAL PROPERTY "${prop}")
  foreach(_v IN LISTS ARGN)
    list(APPEND _cur "${_v}")
  endforeach()
  if(_cur)
    list(REMOVE_DUPLICATES _cur)
  endif()
  set_property(GLOBAL PROPERTY "${prop}" "${_cur}")
endfunction()

# Return TRUE when `module` equals `prefix` or is below it.
function(_module_deps_matches_prefix out module prefix)
  if("${module}" STREQUAL "${prefix}")
    set(${out} TRUE PARENT_SCOPE)
    return()
  endif()
  string(FIND "${module}" "${prefix}/" _pos)
  if(_pos EQUAL 0)
    set(${out} TRUE PARENT_SCOPE)
  else()
    set(${out} FALSE PARENT_SCOPE)
  endif()
endfunction()

# Apply the namespace's default options to one compiled module target.
# INTERFACE modules are intentionally skipped: they have no compilation unit,
# and adding PRIVATE compile/link requirements to them is meaningless.
function(_module_deps_apply_default_options tgt module)
  get_target_property(_type "${tgt}" TYPE)
  if(_type STREQUAL "INTERFACE_LIBRARY")
    return()
  endif()

  _module_deps_ns_key(_nk "${MODULE_DEPS_NAMESPACE}")
  get_property(_includes GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_INCLUDES_${_nk}")
  get_property(_excludes GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_EXCLUDES_${_nk}")

  set(_apply TRUE)
  if(_includes)
    set(_apply FALSE)
    foreach(_prefix IN LISTS _includes)
      _module_deps_matches_prefix(_match "${module}" "${_prefix}")
      if(_match)
        set(_apply TRUE)
        break()
      endif()
    endforeach()
  endif()
  if(_apply)
    foreach(_prefix IN LISTS _excludes)
      _module_deps_matches_prefix(_match "${module}" "${_prefix}")
      if(_match)
        set(_apply FALSE)
        break()
      endif()
    endforeach()
  endif()
  if(NOT _apply)
    return()
  endif()

  get_property(_defs GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_DEFINITIONS_${_nk}")
  get_property(_pdefs GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_PUBLIC_DEFINITIONS_${_nk}")
  get_property(_cxx_defs GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_CXX_DEFINITIONS_${_nk}")
  get_property(_c_defs GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_C_DEFINITIONS_${_nk}")
  get_property(_opts GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_COMPILE_OPTIONS_${_nk}")
  get_property(_cxx_opts GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_CXX_COMPILE_OPTIONS_${_nk}")
  get_property(_c_opts GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_C_COMPILE_OPTIONS_${_nk}")
  get_property(_lopts GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_LINK_OPTIONS_${_nk}")
  get_property(_ldirs GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_LINK_DIRS_${_nk}")
  get_property(_libs GLOBAL PROPERTY "MODULE_DEPS_DEFAULT_LINK_LIBRARIES_${_nk}")

  if(_defs)
    target_compile_definitions("${tgt}" PRIVATE ${_defs})
  endif()
  if(_pdefs)
    target_compile_definitions("${tgt}" PUBLIC ${_pdefs})
  endif()
  if(_opts)
    target_compile_options("${tgt}" PRIVATE ${_opts})
  endif()
  foreach(_def IN LISTS _cxx_defs)
    target_compile_definitions("${tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:CXX>:${_def}>")
  endforeach()
  foreach(_def IN LISTS _c_defs)
    target_compile_definitions("${tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:C>:${_def}>")
  endforeach()
  foreach(_opt IN LISTS _cxx_opts)
    target_compile_options("${tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:CXX>:${_opt}>")
  endforeach()
  foreach(_opt IN LISTS _c_opts)
    target_compile_options("${tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:C>:${_opt}>")
  endforeach()
  if(_lopts)
    target_link_options("${tgt}" PUBLIC ${_lopts})
  endif()
  if(_ldirs)
    set(_bi_ldirs "")
    foreach(_d IN LISTS _ldirs)
      list(APPEND _bi_ldirs "$<BUILD_INTERFACE:${_d}>")
    endforeach()
    target_link_directories("${tgt}" PUBLIC ${_bi_ldirs})
  endif()
  if(_libs)
    target_link_libraries("${tgt}" PRIVATE ${_libs})
  endif()
endfunction()

# module_deps_default_options: project/namespace-wide baseline options applied
# to every subsequently declared non-INTERFACE module.
#
# Must be called before the first module_deps() in the current namespace.
function(module_deps_default_options)
  cmake_parse_arguments(_MDO ""
    ""
    "DEFINITIONS;PUBLIC_DEFINITIONS;CXX_DEFINITIONS;C_DEFINITIONS;COMPILE_OPTIONS;CXX_COMPILE_OPTIONS;C_COMPILE_OPTIONS;LINK_OPTIONS;LINK_DIRS;LINK_LIBRARIES;INCLUDE;EXCLUDE"
    ${ARGN})
  if(_MDO_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR
      "module_deps_default_options: unexpected argument '${_MDO_UNPARSED_ARGUMENTS}'; "
      "expected DEFINITIONS/PUBLIC_DEFINITIONS/CXX_DEFINITIONS/C_DEFINITIONS/"
      "COMPILE_OPTIONS/CXX_COMPILE_OPTIONS/C_COMPILE_OPTIONS/LINK_OPTIONS/LINK_DIRS/"
      "LINK_LIBRARIES/INCLUDE/EXCLUDE")
  endif()

  _module_deps_register_namespace("${MODULE_DEPS_NAMESPACE}" "${MODULE_DEPS_SOURCE_ROOT}")
  _module_deps_ns_key(_nk "${MODULE_DEPS_NAMESPACE}")
  get_property(_existing GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
  if(_existing)
    message(FATAL_ERROR
      "module_deps_default_options: call before any module_deps() in this namespace "
      "(already declared: ${_existing})")
  endif()

  set(_includes "")
  foreach(_p IN LISTS _MDO_INCLUDE)
    cmake_path(NORMAL_PATH _p)
    list(APPEND _includes "${_p}")
  endforeach()
  set(_excludes "")
  foreach(_p IN LISTS _MDO_EXCLUDE)
    cmake_path(NORMAL_PATH _p)
    list(APPEND _excludes "${_p}")
  endforeach()
  _module_deps_abs_paths(_link_dirs ${_MDO_LINK_DIRS})

  _module_deps_default_append("MODULE_DEPS_DEFAULT_DEFINITIONS_${_nk}" ${_MDO_DEFINITIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_PUBLIC_DEFINITIONS_${_nk}" ${_MDO_PUBLIC_DEFINITIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_CXX_DEFINITIONS_${_nk}" ${_MDO_CXX_DEFINITIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_C_DEFINITIONS_${_nk}" ${_MDO_C_DEFINITIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_COMPILE_OPTIONS_${_nk}" ${_MDO_COMPILE_OPTIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_CXX_COMPILE_OPTIONS_${_nk}" ${_MDO_CXX_COMPILE_OPTIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_C_COMPILE_OPTIONS_${_nk}" ${_MDO_C_COMPILE_OPTIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_LINK_OPTIONS_${_nk}" ${_MDO_LINK_OPTIONS})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_LINK_DIRS_${_nk}" ${_link_dirs})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_LINK_LIBRARIES_${_nk}" ${_MDO_LINK_LIBRARIES})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_INCLUDES_${_nk}" ${_includes})
  _module_deps_default_append("MODULE_DEPS_DEFAULT_EXCLUDES_${_nk}" ${_excludes})
endfunction()

function(module_deps_options module)
  cmake_path(NORMAL_PATH module)
  _module_deps_target_lookup(_tgt "${module}")
  if(NOT TARGET "${_tgt}")
    message(FATAL_ERROR
      "module_deps_options: module '${module}' is not declared; call module_deps() first")
  endif()
  get_target_property(_type "${_tgt}" TYPE)

  set(_defs "")
  set(_cxx_defs "")
  set(_c_defs "")
  set(_opts "")
  set(_cxx_opts "")
  set(_c_opts "")
  set(_lopts "")
  set(_ldirs "")
  set(_std "")
  set(_unity "")
  set(_private "")
  set(_internal "")
  set(_generated "")
  set(_mode "")
  foreach(_a IN LISTS ARGN)
    if(_a STREQUAL "INCLUDE_DIRS")
      message(FATAL_ERROR
        "module_deps_options: INCLUDE_DIRS is not allowed; a module's include roots are "
        "fixed to its own inc/ plus its declared dependencies. Use PRIVATE_INCLUDE for "
        "module-private headers or GENERATED_INCLUDE for generated directories.")
    elseif(_a STREQUAL "DEFINITIONS" OR _a STREQUAL "CXX_DEFINITIONS"
           OR _a STREQUAL "C_DEFINITIONS" OR _a STREQUAL "COMPILE_OPTIONS"
           OR _a STREQUAL "CXX_COMPILE_OPTIONS" OR _a STREQUAL "C_COMPILE_OPTIONS"
           OR _a STREQUAL "LINK_OPTIONS" OR _a STREQUAL "LINK_DIRS"
           OR _a STREQUAL "STANDARD" OR _a STREQUAL "UNITY"
           OR _a STREQUAL "PRIVATE_INCLUDE" OR _a STREQUAL "INTERNAL_INCLUDE"
           OR _a STREQUAL "GENERATED_INCLUDE")
      set(_mode "${_a}")
    elseif(_mode STREQUAL "DEFINITIONS")
      list(APPEND _defs "${_a}")
    elseif(_mode STREQUAL "CXX_DEFINITIONS")
      list(APPEND _cxx_defs "${_a}")
    elseif(_mode STREQUAL "C_DEFINITIONS")
      list(APPEND _c_defs "${_a}")
    elseif(_mode STREQUAL "COMPILE_OPTIONS")
      list(APPEND _opts "${_a}")
    elseif(_mode STREQUAL "CXX_COMPILE_OPTIONS")
      list(APPEND _cxx_opts "${_a}")
    elseif(_mode STREQUAL "C_COMPILE_OPTIONS")
      list(APPEND _c_opts "${_a}")
    elseif(_mode STREQUAL "LINK_OPTIONS")
      list(APPEND _lopts "${_a}")
    elseif(_mode STREQUAL "LINK_DIRS")
      list(APPEND _ldirs "${_a}")
    elseif(_mode STREQUAL "STANDARD")
      set(_std "${_a}")
    elseif(_mode STREQUAL "UNITY")
      set(_unity "${_a}")
    elseif(_mode STREQUAL "PRIVATE_INCLUDE")
      list(APPEND _private "${_a}")
    elseif(_mode STREQUAL "INTERNAL_INCLUDE")
      list(APPEND _internal "${_a}")
    elseif(_mode STREQUAL "GENERATED_INCLUDE")
      list(APPEND _generated "${_a}")
    else()
      message(FATAL_ERROR
        "module_deps_options: unexpected argument '${_a}'; expected "
        "DEFINITIONS/CXX_DEFINITIONS/C_DEFINITIONS/COMPILE_OPTIONS/"
        "CXX_COMPILE_OPTIONS/C_COMPILE_OPTIONS/LINK_OPTIONS/LINK_DIRS/STANDARD/UNITY/"
        "PRIVATE_INCLUDE/INTERNAL_INCLUDE/GENERATED_INCLUDE first")
    endif()
  endforeach()

  _module_deps_module_paths(_privdirs "${module}" ${_private})
  _module_deps_module_paths(_intdirs "${module}" ${_internal})
  _module_deps_module_paths(_gendirs "${module}" ${_generated})

  if(_type STREQUAL "INTERFACE_LIBRARY")
    if(_privdirs OR _intdirs OR _defs OR _cxx_defs OR _c_defs OR _opts OR _cxx_opts OR _c_opts OR _lopts OR _ldirs OR _std OR _unity)
      message(FATAL_ERROR
        "module_deps_options: header-only module '${module}' has no compilation unit; "
        "only GENERATED_INCLUDE is supported (add src/ for PRIVATE_INCLUDE/INTERNAL_INCLUDE)")
    endif()
    if(_gendirs)
      foreach(_d IN LISTS _gendirs)
        target_include_directories("${_tgt}" INTERFACE "$<BUILD_INTERFACE:${_d}>")
      endforeach()
      _module_deps_add_include_property("${_tgt}" MODULE_DEPS_GENERATED_INCS ${_gendirs})
    endif()
    return()
  endif()

  if(_unity)
    set_target_properties("${_tgt}" PROPERTIES UNITY_BUILD ON)
    string(MAKE_C_IDENTIFIER "MD_UNITY_${_tgt}" _uid)
    set_target_properties("${_tgt}" PROPERTIES UNITY_BUILD_UNIQUE_ID "${_uid}")
  endif()
  if(_std)
    target_compile_features("${_tgt}" PRIVATE "cxx_std_${_std}")
  endif()
  if(_defs)
    target_compile_definitions("${_tgt}" PRIVATE ${_defs})
  endif()
  if(_opts)
    target_compile_options("${_tgt}" PRIVATE ${_opts})
  endif()
  foreach(_def IN LISTS _cxx_defs)
    target_compile_definitions("${_tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:CXX>:${_def}>")
  endforeach()
  foreach(_def IN LISTS _c_defs)
    target_compile_definitions("${_tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:C>:${_def}>")
  endforeach()
  foreach(_opt IN LISTS _cxx_opts)
    target_compile_options("${_tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:CXX>:${_opt}>")
  endforeach()
  foreach(_opt IN LISTS _c_opts)
    target_compile_options("${_tgt}" PRIVATE
      "$<$<COMPILE_LANGUAGE:C>:${_opt}>")
  endforeach()
  if(_lopts)
    target_link_options("${_tgt}" PUBLIC ${_lopts})
  endif()
  if(_ldirs)
    _module_deps_abs_paths(_abs_ldirs ${_ldirs})
    # BUILD_INTERFACE so absolute build paths never leak into an installed
    # export (they are meaningless/relocatable-hostile downstream).
    set(_bi_ldirs "")
    foreach(_d IN LISTS _abs_ldirs)
      list(APPEND _bi_ldirs "$<BUILD_INTERFACE:${_d}>")
    endforeach()
    target_link_directories("${_tgt}" PUBLIC ${_bi_ldirs})
  endif()
  if(_privdirs)
    foreach(_d IN LISTS _privdirs)
      target_include_directories("${_tgt}" PRIVATE "${_d}")
    endforeach()
    _module_deps_add_include_property("${_tgt}" MODULE_DEPS_PRIVATE_INCS ${_privdirs})
  endif()
  if(_intdirs)
    foreach(_d IN LISTS _intdirs)
      target_include_directories("${_tgt}" PRIVATE "${_d}")
    endforeach()
    _module_deps_add_include_property("${_tgt}" MODULE_DEPS_INTERNAL_INCS ${_intdirs})
  endif()
  if(_gendirs)
    set(_gen_visibility "PUBLIC")
    if(_type STREQUAL "EXECUTABLE")
      set(_gen_visibility "PRIVATE")
    endif()
    foreach(_d IN LISTS _gendirs)
      target_include_directories("${_tgt}" ${_gen_visibility} "$<BUILD_INTERFACE:${_d}>")
    endforeach()
    _module_deps_add_include_property("${_tgt}" MODULE_DEPS_GENERATED_INCS ${_gendirs})
  endif()
endfunction()

# --- internal: render a JSON string array from ARGN ---------------------------
function(_module_deps_json_array out)
  set(_s "[")
  set(_first TRUE)
  foreach(_x IN LISTS ARGN)
    if(_first)
      set(_first FALSE)
    else()
      string(APPEND _s ", ")
    endif()
    string(APPEND _s "\"${_x}\"")
  endforeach()
  string(APPEND _s "]")
  set(${out} "${_s}" PARENT_SCOPE)
endfunction()

# -----------------------------------------------------------------------------
# module_deps_export_includes(<file>)
#   Analyse the *actual* include graph (resolved #include edges, reusing the same
#   resolution as module_deps_check) and write JSON per module:
#       { "module": "...",
#         "declared":   [...],   # module_deps() dependencies
#         "actual":     [...],   # modules actually included
#         "undeclared": [...],   # included but not declared (violations)
#         "unused":     [...] }  # declared but never included
#   Useful to audit that declared dependencies match real usage.
# -----------------------------------------------------------------------------
function(module_deps_export_includes outfile)
  # args: [NAMESPACE <ns>]
  set(_nsarg "")
  set(_rest ${ARGN})
  list(FIND _rest "NAMESPACE" _nsi)
  if(NOT _nsi EQUAL -1)
    math(EXPR _nsv "${_nsi}+1")
    list(GET _rest ${_nsv} _nsarg)
  endif()

  # Build rows "namespace|module|target"
  set(_rows "")
  if(NOT "${_nsarg}" STREQUAL "")
    set(_sel "${_nsarg}")
    _module_deps_ns_key(_nk "${_sel}")
    set(MODULE_DEPS_NAMESPACE "${_sel}")
    get_property(_mods GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_m IN LISTS _mods)
      _module_deps_target_lookup(_t "${_m}")
      list(APPEND _rows "${_sel}|${_m}|${_t}")
    endforeach()
  elseif(NOT "${MODULE_DEPS_NAMESPACE}" STREQUAL "")
    set(_sel "${MODULE_DEPS_NAMESPACE}")
    _module_deps_ns_key(_nk "${_sel}")
    get_property(_mods GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_nk}")
    foreach(_m IN LISTS _mods)
      _module_deps_target_lookup(_t "${_m}")
      list(APPEND _rows "${_sel}|${_m}|${_t}")
    endforeach()
  else()
    get_property(_keys GLOBAL PROPERTY MODULE_DEPS_NS_LIST)
    foreach(_k IN LISTS _keys)
      get_property(_sel GLOBAL PROPERTY "MODULE_DEPS_NSNAME_${_k}")
      set(MODULE_DEPS_NAMESPACE "${_sel}")
      get_property(_mods GLOBAL PROPERTY "MODULE_DEPS_MODULES_${_k}")
      foreach(_m IN LISTS _mods)
        _module_deps_target_lookup(_t "${_m}")
        list(APPEND _rows "${_sel}|${_m}|${_t}")
      endforeach()
    endforeach()
  endif()

  _module_deps_filter_test_rows(_rows "${_rows}")
  _module_deps_scan_cache_init()
  set(_json "{\n  \"modules\": [")
  set(_first_mod TRUE)
  foreach(_row IN LISTS _rows)
    string(REPLACE "|" ";" _r "${_row}")
    list(GET _r 0 _ns)
    list(GET _r 1 _m)
    list(GET _r 2 _t)
    set(MODULE_DEPS_NAMESPACE "${_ns}")
    _module_deps_scan_includes("${_m}" FALSE _edges _ignore_viol)
    get_property(_deps GLOBAL PROPERTY "MODULE_DEPS_DEPS_${_t}")

    set(_owners "")
    foreach(_e IN LISTS _edges)
      string(REPLACE "|" ";" _parts "${_e}")
      list(GET _parts 1 _owner)
      list(APPEND _owners "${_owner}")
    endforeach()
    if(_owners)
      list(REMOVE_DUPLICATES _owners)
      list(SORT _owners)
    endif()

    set(_undeclared "")
    foreach(_o IN LISTS _owners)
      list(FIND _deps "${_o}" _i)
      if(_i EQUAL -1)
        list(APPEND _undeclared "${_o}")
      endif()
    endforeach()

    set(_unused "")
    foreach(_d IN LISTS _deps)
      list(FIND _owners "${_d}" _i)
      if(_i EQUAL -1)
        list(APPEND _unused "${_d}")
      endif()
    endforeach()

    _module_deps_json_array(_j_declared ${_deps})
    _module_deps_json_array(_j_actual ${_owners})
    _module_deps_json_array(_j_undeclared ${_undeclared})
    _module_deps_json_array(_j_unused ${_unused})

    if(_first_mod)
      set(_first_mod FALSE)
    else()
      string(APPEND _json ",")
    endif()
    string(APPEND _json "\n    {\"module\": \"${_m}\", \"declared\": ${_j_declared}, \"actual\": ${_j_actual}, \"undeclared\": ${_j_undeclared}, \"unused\": ${_j_unused}")
    if(NOT "${_ns}" STREQUAL "")
      string(APPEND _json ", \"namespace\": \"${_ns}\"")
    endif()
    string(APPEND _json "}")
  endforeach()
  if(NOT _first_mod)
    string(APPEND _json "\n  ")
  endif()
  string(APPEND _json "]\n}\n")

  file(WRITE "${outfile}" "${_json}")
  get_filename_component(_abs "${outfile}" ABSOLUTE)
  _module_deps_scan_cache_flush()
  message(STATUS "module_deps: include-edge report written to ${_abs}")
endfunction()

# --- internal: locate protoc + libprotobuf once -------------------------------
function(_module_deps_enable_protobuf)
  get_property(_done GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_ENABLED)
  if(_done)
    return()
  endif()

  set(_lib "")
  set(_protoc "")
  set(_incs "")
  set(_pb_pkg "")
  set(_pb_pkg_config FALSE)

  # Prefer protobuf's own CMake config: its protobuf::libprotobuf target carries
  # the abseil dependencies that modern protobuf requires at link time.
  find_package(protobuf CONFIG QUIET)
  if(TARGET protobuf::libprotobuf)
    set(_lib "protobuf::libprotobuf")
    set(_pb_pkg "protobuf")
    set(_pb_pkg_config TRUE)
    get_target_property(_incs protobuf::libprotobuf INTERFACE_INCLUDE_DIRECTORIES)
    if(TARGET protobuf::protoc)
      set(_protoc "protobuf::protoc")
    endif()
  endif()

  # Fall back to the classic FindProtobuf module.
  if(NOT _lib)
    find_package(Protobuf REQUIRED)
    set(_pb_pkg "Protobuf")
    set(_incs "${Protobuf_INCLUDE_DIRS}")
    if(TARGET protobuf::libprotobuf)
      set(_lib "protobuf::libprotobuf")
    else()
      set(_lib "${Protobuf_LIBRARIES}")
    endif()
    if(NOT _protoc AND Protobuf_PROTOC_EXECUTABLE)
      set(_protoc "${Protobuf_PROTOC_EXECUTABLE}")
    endif()
  endif()

  if(NOT _protoc)
    if(Protobuf_PROTOC_EXECUTABLE)
      set(_protoc "${Protobuf_PROTOC_EXECUTABLE}")
    elseif(TARGET protobuf::protoc)
      set(_protoc "protobuf::protoc")
    else()
      find_program(_protoc NAMES protoc)
    endif()
  endif()

  if(NOT _lib OR NOT _protoc)
    message(FATAL_ERROR
      "module_deps: protobuf not found (need libprotobuf + protoc; install protobuf-dev)")
  endif()

  # Directories that contain the well-known google/protobuf/*.proto files.
  set(_proto_paths "")
  if(_incs)
    foreach(_i IN LISTS _incs)
      if(IS_DIRECTORY "${_i}")
        list(APPEND _proto_paths "${_i}")
      endif()
    endforeach()
  endif()

  set_property(GLOBAL PROPERTY MODULE_DEPS_PROTOC "${_protoc}")
  set_property(GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_TARGET "${_lib}")
  set_property(GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_PACKAGE "${_pb_pkg}")
  if(_pb_pkg_config)
    set_property(GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_PACKAGE_CONFIG TRUE)
  endif()
  set_property(GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_PROTO_PATHS "${_proto_paths}")
  set_property(GLOBAL PROPERTY MODULE_DEPS_PROTOBUF_ENABLED TRUE)
  set_property(GLOBAL PROPERTY MODULE_DEPS_NEEDS_PROTOBUF TRUE)
endfunction()

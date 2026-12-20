# Shared architecture/variant configuration for the reusable module_deps project.
include_guard(GLOBAL)

set(MODULE_DEPS_TARGET_ARCH "${CMAKE_SYSTEM_PROCESSOR}" CACHE STRING
    "Target architecture (x86_64, aarch64, ...)")
if(MODULE_DEPS_TARGET_ARCH STREQUAL "AMD64")
  set(MODULE_DEPS_TARGET_ARCH "x86_64" CACHE STRING "" FORCE)
endif()
set(MODULE_DEPS_VARIANT "release" CACHE STRING
    "Build/product variant (release, debug, asan, tsan, coverage)")
set(_md_variant_file "${CMAKE_CURRENT_LIST_DIR}/variants/${MODULE_DEPS_VARIANT}.cmake")
if(NOT EXISTS "${_md_variant_file}")
  message(FATAL_ERROR
    "Unknown MODULE_DEPS_VARIANT='${MODULE_DEPS_VARIANT}'; expected one of "
    "release, debug, asan, tsan, coverage")
endif()
include("${_md_variant_file}")
string(TOUPPER "${MODULE_DEPS_TARGET_ARCH}" _md_arch_upper)
string(TOUPPER "${MODULE_DEPS_VARIANT}" _md_variant_upper)
add_compile_definitions(
  MODULE_DEPS_ARCH_${_md_arch_upper}=1
  MODULE_DEPS_VARIANT_${_md_variant_upper}=1)

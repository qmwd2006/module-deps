# Cross toolchain: x86_64 Linux (GNU ABI), for use from a non-x86 host.
# Compilers can be overridden with -DMODULE_DEPS_C_COMPILER=... / CXX_COMPILER=...
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR x86_64)

if(CMAKE_HOST_SYSTEM_PROCESSOR MATCHES "x86_64|AMD64")
  set(_md_native_hint gcc g++)
else()
  set(_md_native_hint)
endif()
if(NOT CMAKE_C_COMPILER)
  find_program(CMAKE_C_COMPILER
    NAMES x86_64-linux-gnu-gcc x86_64-alpine-linux-musl-gcc x86_64-pc-linux-gnu-gcc ${_md_native_hint})
endif()
if(NOT CMAKE_CXX_COMPILER)
  find_program(CMAKE_CXX_COMPILER
    NAMES x86_64-linux-gnu-g++ x86_64-alpine-linux-musl-g++ x86_64-pc-linux-gnu-g++ ${_md_native_hint})
endif()
if(NOT CMAKE_CXX_COMPILER)
  message(FATAL_ERROR
    "x86_64 toolchain: no C++ compiler found (tried x86_64-linux-gnu-g++, "
    "x86_64-alpine-linux-musl-g++, x86_64-pc-linux-gnu-g++, g++). "
    "Install a cross compiler or set -DMODULE_DEPS_CXX_COMPILER=...")
endif()

foreach(_root /usr/x86_64-linux-gnu /usr)
  if(IS_DIRECTORY "${_root}")
    list(APPEND CMAKE_FIND_ROOT_PATH "${_root}")
  endif()
endforeach()
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

if(DEFINED MODULE_DEPS_SYSROOT AND NOT MODULE_DEPS_SYSROOT STREQUAL "")
  set(CMAKE_SYSROOT "${MODULE_DEPS_SYSROOT}")
endif()
if(DEFINED MODULE_DEPS_EMULATOR AND NOT MODULE_DEPS_EMULATOR STREQUAL "")
  set(CMAKE_CROSSCOMPILING_EMULATOR "${MODULE_DEPS_EMULATOR}")
endif()

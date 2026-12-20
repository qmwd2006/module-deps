#!/usr/bin/env bash
# new_module.sh - scaffold a module and insert its module_deps() declaration.
#
# Usage: scripts/new_module.sh [--root DIR] [--cmake FILE] [--exe] <module> [dep...]
#   <module>  path relative to the root, e.g. code/tools/mylib
#   dep...    modules this module depends on
set -euo pipefail

usage() {
  sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}

ROOT=""
CMAKE_FILE=""
EXE=0
MODULE=""
DEPS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)  ROOT="${2:?--root needs a value}"; shift 2 ;;
    --cmake) CMAKE_FILE="${2:?--cmake needs a value}"; shift 2 ;;
    --exe)   EXE=1; shift ;;
    -h|--help) usage ;;
    -*) echo "new_module.sh: unknown option '$1'" >&2; usage ;;
    *)
      if [[ -z "${MODULE}" ]]; then
        MODULE="$1"
      else
        DEPS+=("$1")
      fi
      shift
      ;;
  esac
done

[[ -n "${MODULE}" ]] || usage

if ! [[ "${MODULE}" =~ ^[a-z0-9_]+(/[a-z0-9_]+)+$ ]]; then
  echo "new_module.sh: invalid module name '${MODULE}' (need <layer>/<path...>)" >&2
  exit 1
fi

if [[ -z "${ROOT}" ]]; then
  ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
ROOT="$(cd "${ROOT}" && pwd)"
if [[ -z "${CMAKE_FILE}" ]]; then
  CMAKE_FILE="${ROOT}/CMakeLists.txt"
fi

MOD_DIR="${ROOT}/${MODULE}"
if [[ -d "${MOD_DIR}" ]]; then
  echo "new_module.sh: '${MOD_DIR}' already exists" >&2
  exit 1
fi

NAME="${MODULE##*/}"
NS="${MODULE//\//_}"

if [[ "${EXE}" -eq 0 ]]; then
  mkdir -p "${MOD_DIR}/inc/${NAME}" "${MOD_DIR}/src"
  cat > "${MOD_DIR}/inc/${NAME}/${NAME}.hpp" <<EOF
#pragma once

namespace ${NS} {
int value();
}
EOF
  cat > "${MOD_DIR}/src/${NAME}.cpp" <<EOF
#include "${NAME}/${NAME}.hpp"

namespace ${NS} {
int value() { return 0; }
}
EOF
else
  mkdir -p "${MOD_DIR}/src"
  printf 'int main() { return 0; }\n' > "${MOD_DIR}/src/main.cpp"
fi

DECL="module_deps(${MODULE}"
if [[ ${#DEPS[@]} -gt 0 ]]; then
  for d in "${DEPS[@]}"; do DECL+=" ${d}"; done
fi
DECL+=")"

if [[ -f "${CMAKE_FILE}" ]]; then
  awk -v decl="${DECL}" '
    !done && /^module_deps_check[[:space:]]*\(/ { print decl; done=1 }
    !done && /^module_deps_install[[:space:]]*\(/ { print decl; done=1 }
    { print }
    END { if (!done) print decl }
  ' "${CMAKE_FILE}" > "${CMAKE_FILE}.tmp"
  mv "${CMAKE_FILE}.tmp" "${CMAKE_FILE}"
  echo "new_module.sh: declared '${DECL}' in ${CMAKE_FILE}"
else
  echo "new_module.sh: ${CMAKE_FILE} not found; add manually: ${DECL}" >&2
fi

echo "new_module.sh: created ${MOD_DIR}"
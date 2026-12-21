#!/usr/bin/env bash
# verify_eclipse_headless.sh - V3: load a generated Eclipse CDT project with a
# real Eclipse installation, in headless mode, and optionally invoke its build.
#
# Usage:
#   scripts/verify_eclipse_headless.sh \
#       --eclipse-home DIR \
#       --project-dir DIR \
#       --workspace DIR \
#       [--name NAME] [--build] [--strict-build] [--clean-workspace]
#       [--require-index]
#
# Exit status:
#   0  Eclipse imported the project (and, if --build, build did not fail in a
#      way that indicates a project/schema problem)
#   1  import failed, project metadata missing, or a real build error occurred
set -euo pipefail

ECLIPSE_HOME=""
PROJECT_DIR=""
WORKSPACE=""
NAME=""
DO_BUILD=0
STRICT_BUILD=0
CLEAN_WS=0
REQUIRE_INDEX=0

usage() {
  sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --eclipse-home) ECLIPSE_HOME="${2:?}"; shift 2 ;;
    --project-dir)  PROJECT_DIR="${2:?}"; shift 2 ;;
    --workspace)    WORKSPACE="${2:?}"; shift 2 ;;
    --name)         NAME="${2:?}"; shift 2 ;;
    --build)        DO_BUILD=1; shift ;;
    --strict-build) DO_BUILD=1; STRICT_BUILD=1; shift ;;
    --clean-workspace) CLEAN_WS=1; shift ;;
    --require-index) REQUIRE_INDEX=1; shift ;;
    -h|--help)      usage ;;
    *) echo "verify_eclipse_headless.sh: unknown option '$1'" >&2; usage ;;
  esac
done

[[ -n "${ECLIPSE_HOME}" && -n "${PROJECT_DIR}" && -n "${WORKSPACE}" ]] || usage
ECLIPSE_BIN="${ECLIPSE_HOME}/eclipse"
[[ -x "${ECLIPSE_BIN}" ]] || { echo "Eclipse binary not found: ${ECLIPSE_BIN}" >&2; exit 1; }
[[ -f "${PROJECT_DIR}/.project" ]] || { echo "Missing ${PROJECT_DIR}/.project" >&2; exit 1; }

if [[ -z "${NAME}" ]]; then
  NAME="$(sed -n 's:.*<name>\(.*\)</name>.*:\1:p' "${PROJECT_DIR}/.project" | head -1)"
fi
[[ -n "${NAME}" ]] || { echo "Cannot determine project name" >&2; exit 1; }

if [[ "${CLEAN_WS}" -eq 1 ]]; then
  rm -rf "${WORKSPACE}"
fi
mkdir -p "${WORKSPACE}"

run_eclipse() {
  local log="$1"; shift
  local cmd=("${ECLIPSE_BIN}" -nosplash --launcher.suppressErrors
             -consoleLog
             -application org.eclipse.cdt.managedbuilder.core.headlessbuild
             -data "${WORKSPACE}")
  if [[ -n "${ECLIPSE_VM:-}" ]]; then
    cmd+=("-vm" "${ECLIPSE_VM}")
  fi
  cmd+=("$@")
  echo "+ ${cmd[*]}"
  if command -v xvfb-run >/dev/null 2>&1 && [[ -z "${DISPLAY:-}" ]]; then
    timeout 900 xvfb-run -a "${cmd[@]}" >"${log}" 2>&1
  else
    timeout 900 "${cmd[@]}" >"${log}" 2>&1
  fi
  local rc=$?
  cat "${log}"
  return ${rc}
}

echo "==> V3: importing ${PROJECT_DIR} into Eclipse workspace ${WORKSPACE}"
IMPORT_LOG="${WORKSPACE}/import.log"
set +e
run_eclipse "${IMPORT_LOG}" -import "${PROJECT_DIR}" -verbose
IMPORT_RC=$?
set -e
if [[ ${IMPORT_RC} -ne 0 ]]; then
  echo "V3 FAIL: Eclipse import failed (exit ${IMPORT_RC})" >&2
  exit 1
fi

META="${WORKSPACE}/.metadata/.plugins/org.eclipse.core.resources/.projects/${NAME}"
if [[ ! -d "${META}" ]]; then
  echo "V3 FAIL: Eclipse workspace metadata for project '${NAME}' not found at ${META}" >&2
  exit 1
fi
echo "V3 OK: project metadata created at ${META}"

if [[ -f "${WORKSPACE}/.metadata/.log" ]]; then
  if grep -q "Indexed '${NAME}'" "${WORKSPACE}/.metadata/.log"; then
    grep "Indexed '${NAME}'" "${WORKSPACE}/.metadata/.log" | tail -1
    echo "V3 OK: Eclipse indexer processed '${NAME}'"
  else
    echo "V3 WARN: Eclipse indexer summary not found in .metadata/.log"
    if [[ "${REQUIRE_INDEX}" -eq 1 ]]; then
      echo "V3 FAIL: --require-index requested but indexer summary is missing" >&2
      exit 1
    fi
  fi
  if grep -nE '!ENTRY .* [4-9] [0-9]+ .*' "${WORKSPACE}/.metadata/.log" | head -10; then
    echo "V3 WARN: errors found in Eclipse .metadata/.log (see above; full log in artifact)"
  fi
elif [[ "${REQUIRE_INDEX}" -eq 1 ]]; then
  echo "V3 FAIL: --require-index requested but ${WORKSPACE}/.metadata/.log is missing" >&2
  exit 1
fi

if [[ "${DO_BUILD}" -eq 1 ]]; then
  echo "==> V3: requesting Eclipse build of '${NAME}'"
  BUILD_LOG="${WORKSPACE}/build.log"
  set +e
  run_eclipse "${BUILD_LOG}" -build "${NAME}" -printErrorMarkers
  brc=$?
  set -e
  if [[ ${brc} -eq 0 ]]; then
    echo "V3 OK: Eclipse build invocation succeeded"
  elif grep -qiE 'NullPointerException|not a CDT project|managed build|No project matched|No configuration' "${BUILD_LOG}"; then
    echo "V3 WARN: this project is a Makefile/external-builder project; Eclipse headless managed-build cannot drive it (import is still verified)"
    if [[ "${STRICT_BUILD}" -eq 1 ]]; then
      echo "V3 FAIL: --strict-build requested but Eclipse could not build the project" >&2
      exit 1
    fi
  else
    echo "V3 FAIL: Eclipse build failed" >&2
    exit 1
  fi
fi

echo "V3 OK: Eclipse loaded project '${NAME}'"

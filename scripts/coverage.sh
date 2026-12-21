#!/usr/bin/env bash
# coverage.sh - build with coverage and generate text/XML/HTML reports.
#
# Usage:
#   scripts/coverage.sh [--arch ARCH] [--build-dir DIR] [--no-build]
#                       [--filter REGEX] [--test-regex REGEX]
#
# Requires gcovr (apk add gcovr / apt install gcovr) and gcc/gcov.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${MODULE_DEPS_PROJECT_ROOT:-}"
EXAMPLE="${MODULE_DEPS_EXAMPLE:-simple1}"
SOURCE_DIR=""
SOURCE_FILTER="${MODULE_DEPS_SOURCE_FILTER:-}"
TEST_REGEX="${MODULE_DEPS_TEST_REGEX:-}"
ARCH="${ARCH:-}"
BUILD_DIR="${BUILD_DIR:-}"
DO_BUILD=1
DO_TESTS=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project-root) ROOT="${2:?}"; shift 2 ;;
    --example) EXAMPLE="${2:?}"; shift 2 ;;
    --source-dir) SOURCE_DIR="${2:?}"; shift 2 ;;
    --arch) ARCH="${2:?}"; shift 2 ;;
    --build-dir) BUILD_DIR="${2:?}"; shift 2 ;;
    --filter) SOURCE_FILTER="${2:?}"; shift 2 ;;
    --test-regex) TEST_REGEX="${2:?}"; shift 2 ;;
    --no-build) DO_BUILD=0; shift ;;
    --no-tests) DO_TESTS=0; shift ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "coverage.sh: unknown option '$1'" >&2; exit 2 ;;
  esac
done

if [[ -z "${ARCH}" ]]; then
  ARCH="$(uname -m)"
  case "${ARCH}" in
    amd64|x86_64) ARCH="x86_64" ;;
    arm64|aarch64) ARCH="aarch64" ;;
  esac
fi
if [[ -z "${ROOT}" ]]; then
  if [[ -d "${SCRIPT_DIR}/../examples/simple1" ]]; then
    ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
  else
    echo "coverage.sh: --project-root (or MODULE_DEPS_PROJECT_ROOT) is required for installed use" >&2
    exit 2
  fi
fi
if [[ -z "${SOURCE_DIR}" ]]; then
  SOURCE_DIR="${ROOT}/examples/${EXAMPLE}"
fi
if [[ -z "${BUILD_DIR}" ]]; then
  BUILD_DIR="${ROOT}/build/${EXAMPLE}/${ARCH}/coverage"
fi
if [[ -z "${SOURCE_FILTER}" ]]; then
  if [[ "${EXAMPLE}" == "real-leveldb" ]]; then
    SOURCE_FILTER="${SOURCE_DIR}/(code|third_party/leveldb)/.*"
  else
    SOURCE_FILTER="${SOURCE_DIR}/code/.*"
  fi
fi
if [[ -z "${TEST_REGEX}" ]]; then
  if [[ "${EXAMPLE}" == "real-leveldb" ]]; then
    TEST_REGEX='^(leveldb_app|leveldb_tools_usage)$'
  else
    TEST_REGEX='^(run_b1|run_b2)$'
  fi
fi

if [[ "${DO_BUILD}" == "1" ]]; then
  if [[ ! -x "${ROOT}/build.sh" ]]; then
    echo "coverage.sh: ${ROOT}/build.sh not found; build separately and pass --no-build --build-dir" >&2
    exit 2
  fi
  "${ROOT}/build.sh" --clean --example "${EXAMPLE}" --arch "${ARCH}" --variant coverage --no-test
fi

if [[ ! -d "${BUILD_DIR}" ]]; then
  echo "coverage.sh: build dir not found: ${BUILD_DIR}" >&2
  exit 1
fi
if ! command -v gcovr >/dev/null 2>&1; then
  echo "coverage.sh: gcovr not found; install it (apk add gcovr / apt install gcovr)" >&2
  exit 1
fi

if [[ "${DO_TESTS}" == "1" ]]; then
  echo "==> Coverage tests"
  if [[ -n "${TEST_REGEX}" ]]; then
    ctest --test-dir "${BUILD_DIR}" -R "${TEST_REGEX}" --output-on-failure
  fi
  ctest --test-dir "${BUILD_DIR}" -L ft --output-on-failure
fi

OUT="${BUILD_DIR}/coverage"
mkdir -p "${OUT}"
echo "==> gcovr: ${BUILD_DIR} -> ${OUT}"
gcovr --root "${ROOT}" \
  --filter "${SOURCE_FILTER}" \
  --exclude "${ROOT}/build/.*" \
  --txt > "${OUT}/coverage.txt"
gcovr --root "${ROOT}" \
  --filter "${SOURCE_FILTER}" \
  --exclude "${ROOT}/build/.*" \
  --txt-metric branch > "${OUT}/coverage-branches.txt"
gcovr --root "${ROOT}" \
  --filter "${SOURCE_FILTER}" \
  --exclude "${ROOT}/build/.*" \
  --xml-pretty -o "${OUT}/coverage.xml"
gcovr --root "${ROOT}" \
  --filter "${SOURCE_FILTER}" \
  --exclude "${ROOT}/build/.*" \
  --html-details -o "${OUT}/index.html"

echo "==> Line coverage"
tail -20 "${OUT}/coverage.txt"
echo "==> Branch coverage"
tail -20 "${OUT}/coverage-branches.txt"
echo "==> Wrote:"
echo "    ${OUT}/coverage.txt"
echo "    ${OUT}/coverage-branches.txt"
echo "    ${OUT}/coverage.xml"
echo "    ${OUT}/index.html"

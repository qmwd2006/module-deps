#!/usr/bin/env bash
# coverage.sh - build with coverage and generate text/XML/HTML reports.
#
# Usage:
#   scripts/coverage.sh [--arch ARCH] [--build-dir DIR] [--no-build]
#
# Requires gcovr (apk add gcovr / apt install gcovr) and gcc/gcov.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCH="${ARCH:-}"
BUILD_DIR="${BUILD_DIR:-}"
DO_BUILD=1
DO_TESTS=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch) ARCH="${2:?}"; shift 2 ;;
    --build-dir) BUILD_DIR="${2:?}"; shift 2 ;;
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
if [[ -z "${BUILD_DIR}" ]]; then
  BUILD_DIR="${ROOT}/build/${ARCH}/coverage"
fi

if [[ "${DO_BUILD}" == "1" ]]; then
  "${ROOT}/build.sh" --clean --arch "${ARCH}" --variant coverage --no-test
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
  ctest --test-dir "${BUILD_DIR}" -R '^(run_b1|run_b2)$' --output-on-failure
  ctest --test-dir "${BUILD_DIR}" -L ft --output-on-failure
fi

OUT="${BUILD_DIR}/coverage"
mkdir -p "${OUT}"
echo "==> gcovr: ${BUILD_DIR} -> ${OUT}"
gcovr --root "${ROOT}" \
  --filter "${ROOT}/code/.*" \
  --filter "${ROOT}/ft/.*" \
  --exclude "${ROOT}/build/.*" \
  --txt > "${OUT}/coverage.txt"
gcovr --root "${ROOT}" \
  --filter "${ROOT}/code/.*" \
  --filter "${ROOT}/ft/.*" \
  --exclude "${ROOT}/build/.*" \
  --txt-metric branch > "${OUT}/coverage-branches.txt"
gcovr --root "${ROOT}" \
  --filter "${ROOT}/code/.*" \
  --filter "${ROOT}/ft/.*" \
  --exclude "${ROOT}/build/.*" \
  --xml-pretty -o "${OUT}/coverage.xml"
gcovr --root "${ROOT}" \
  --filter "${ROOT}/code/.*" \
  --filter "${ROOT}/ft/.*" \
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

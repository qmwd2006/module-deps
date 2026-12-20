#!/usr/bin/env bash
# build.sh - configure, build, test (and optionally install) the module-deps project.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${BUILD_DIR:-${ROOT}/build}"
BUILD_TYPE="${BUILD_TYPE:-Release}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
STRICT="${MODULE_DEPS_STRICT_HEADERS:-ON}"
CCACHE_OPT="${MODULE_DEPS_USE_CCACHE:-ON}"

usage() {
  cat <<'EOF'
Usage: ./build.sh [options]

  -c, --clean           Remove the build directory first
  -t, --type <TYPE>     CMake build type (default: Release, or $BUILD_TYPE)
  -j, --jobs <N>        Parallel build jobs (default: nproc, or $JOBS)
      --no-strict       Disable the STRICT_PUBLIC_HEADERS configure-time check
      --no-ccache       Disable ccache even if installed
      --no-test         Skip ctest
      --test-only       Run tests only (skip configure/build)
  -i, --install <DIR>   cmake --install into <DIR> after a successful build
  -h, --help            Show this help

Environment overrides: BUILD_DIR, BUILD_TYPE, JOBS,
                       MODULE_DEPS_STRICT_HEADERS, MODULE_DEPS_USE_CCACHE
EOF
}

CLEAN=0
RUN_TEST=1
TEST_ONLY=0
INSTALL_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -c|--clean)   CLEAN=1; shift ;;
    -t|--type)    BUILD_TYPE="${2:?--type needs a value}"; shift 2 ;;
    -j|--jobs)    JOBS="${2:?--jobs needs a value}"; shift 2 ;;
    --no-test)    RUN_TEST=0; shift ;;
    --no-strict)  STRICT=OFF; shift ;;
    --no-ccache)  CCACHE_OPT=OFF; shift ;;
    --test-only)  TEST_ONLY=1; shift ;;
    -i|--install) INSTALL_DIR="${2:?--install needs a directory}"; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "build.sh: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ "${CLEAN}" == "1" ]]; then
  echo "==> Cleaning ${BUILD_DIR}"
  rm -rf "${BUILD_DIR}"
fi

if [[ "${TEST_ONLY}" == "0" ]]; then
  echo "==> Configure (build type: ${BUILD_TYPE}, strict headers: ${STRICT}, ccache: ${CCACHE_OPT})"
  cmake -S "${ROOT}" -B "${BUILD_DIR}" \
    -DCMAKE_BUILD_TYPE="${BUILD_TYPE}" \
    -DMODULE_DEPS_STRICT_HEADERS="${STRICT}" \
    -DMODULE_DEPS_USE_CCACHE="${CCACHE_OPT}"
  echo "==> Build (jobs: ${JOBS})"
  cmake --build "${BUILD_DIR}" -j "${JOBS}"
fi

if [[ "${RUN_TEST}" == "1" ]]; then
  echo "==> Test"
  ctest --test-dir "${BUILD_DIR}" --output-on-failure
fi

if [[ -n "${INSTALL_DIR}" ]]; then
  echo "==> Install -> ${INSTALL_DIR}"
  cmake --install "${BUILD_DIR}" --prefix "${INSTALL_DIR}"
fi

echo "==> Done. Run: ${BUILD_DIR}/code_bin_b1"

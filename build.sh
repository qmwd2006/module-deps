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
      --ft              Run only functional tests (ctest -L functional)
      --eclipse         Generate an Eclipse CDT project from compile_commands.json
      --eclipse-dir DIR Eclipse project directory (default: <repo>/.eclipse)
  -i, --install <DIR>   cmake --install into <DIR> after a successful build
  -h, --help            Show this help

Environment overrides: BUILD_DIR, BUILD_TYPE, JOBS,
                       MODULE_DEPS_STRICT_HEADERS, MODULE_DEPS_USE_CCACHE,
                       ECLIPSE_DIR
EOF
}

CLEAN=0
RUN_TEST=1
TEST_ONLY=0
FT_ONLY=0
ECLIPSE=0
ECLIPSE_DIR="${ECLIPSE_DIR:-}"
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
    --ft)         FT_ONLY=1; shift ;;
    --eclipse)    ECLIPSE=1; shift ;;
    --eclipse-dir) ECLIPSE=1; ECLIPSE_DIR="${2:?--eclipse-dir needs a value}"; shift 2 ;;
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
    -DCMAKE_EXPORT_COMPILE_COMMANDS=ON \
    -DMODULE_DEPS_STRICT_HEADERS="${STRICT}" \
    -DMODULE_DEPS_USE_CCACHE="${CCACHE_OPT}"
  echo "==> Build (jobs: ${JOBS})"
  cmake --build "${BUILD_DIR}" -j "${JOBS}"
fi

if [[ "${RUN_TEST}" == "1" ]]; then
  if [[ "${FT_ONLY}" == "1" ]]; then
    echo "==> Functional tests (ctest -L ft)"
    ctest --test-dir "${BUILD_DIR}" -L ft --output-on-failure
  else
    echo "==> Test"
    ctest --test-dir "${BUILD_DIR}" --output-on-failure
  fi
fi

if [[ "${ECLIPSE}" == "1" ]]; then
  if [[ -z "${ECLIPSE_DIR}" ]]; then
    ECLIPSE_DIR="${ROOT}/.eclipse"
  fi
  mkdir -p "${ECLIPSE_DIR}"
  ECLIPSE_DIR="$(cd "${ECLIPSE_DIR}" && pwd)"
  _cxx="${CXX:-c++}"
  _cc="${CC:-cc}"
  if [[ -f "${BUILD_DIR}/CMakeCache.txt" ]]; then
    _v="$(sed -n 's/^CMAKE_CXX_COMPILER:[^=]*=//p' "${BUILD_DIR}/CMakeCache.txt" | head -1)"
    [[ -n "${_v}" ]] && _cxx="${_v}"
    _v="$(sed -n 's/^CMAKE_C_COMPILER:[^=]*=//p' "${BUILD_DIR}/CMakeCache.txt" | head -1)"
    [[ -n "${_v}" ]] && _cc="${_v}"
  fi
  echo "==> Eclipse project -> ${ECLIPSE_DIR}"
  cmake \
    -DSOURCE_DIR="${ROOT}" \
    -DBUILD_DIR="${BUILD_DIR}" \
    -DPROJECT_DIR="${ECLIPSE_DIR}" \
    -DNAME="$(basename "${ROOT}")" \
    -DCXX="${_cxx}" \
    -DCC="${_cc}" \
    -DBUILD_ARGUMENTS="--build ${BUILD_DIR} -j ${JOBS}" \
    -P "${ROOT}/scripts/gen_eclipse.cmake"
fi

if [[ -n "${INSTALL_DIR}" ]]; then
  echo "==> Install -> ${INSTALL_DIR}"
  cmake --install "${BUILD_DIR}" --prefix "${INSTALL_DIR}"
fi

echo "==> Done. Run: ${BUILD_DIR}/code_bin_b1"

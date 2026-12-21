#!/usr/bin/env bash
# build.sh - configure, build, test (and optionally install) the module-deps project.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${BUILD_DIR:-${ROOT}/build}"
BUILD_TYPE="${BUILD_TYPE:-Release}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
STRICT="${MODULE_DEPS_STRICT_HEADERS:-ON}"
CCACHE_OPT="${MODULE_DEPS_USE_CCACHE:-ON}"
CMAKE_MIN_VERSION="${CMAKE_MIN_VERSION:-3.20}"

version_ge() {
  local IFS=.
  local -a _have=($1) _want=($2)
  local _i _max=${#_have[@]}
  if (( ${#_want[@]} > _max )); then _max=${#_want[@]}; fi
  for ((_i=0; _i<_max; _i++)); do
    local _h="${_have[_i]:-0}" _w="${_want[_i]:-0}"
    if (( _h > _w )); then return 0; fi
    if (( _h < _w )); then return 1; fi
  done
  return 0
}

check_cmake_version() {
  local _version
  if ! command -v cmake >/dev/null 2>&1; then
    echo "build.sh: cmake not found in PATH (require >= ${CMAKE_MIN_VERSION})" >&2
    exit 2
  fi
  _version="$(cmake --version 2>/dev/null | sed -n '1s/.*cmake version \([0-9][0-9.]*\).*/\1/p')"
  if [[ -z "${_version}" ]]; then
    echo "build.sh: could not determine cmake version" >&2
    exit 2
  fi
  if ! version_ge "${_version}" "${CMAKE_MIN_VERSION}"; then
    echo "build.sh: cmake >= ${CMAKE_MIN_VERSION} required; found ${_version}" >&2
    exit 2
  fi
}

check_cmake_version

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
      --ft              Run only functional tests (ctest -L ft)
      --example NAME    Example under examples/ (default: simple1)
      --framework-tests Build/run the root framework test harness
      --arch ARCH       Target arch: x86_64 or aarch64
      --variant VAR     Build variant: release|debug|asan|tsan|coverage
      --preset NAME     Use an arch/variant preset name (e.g. aarch64-cross)
      --with-ft         Keep functional tests enabled for a cross build
      --coverage        Build/run with the coverage variant and write reports
      --eclipse         Generate an Eclipse CDT project from compile_commands.json
      --eclipse-dir DIR Eclipse project directory (default: <repo>/.eclipse)
  -i, --install <DIR>   cmake --install into <DIR> after a successful build
  -h, --help            Show this help

Environment overrides: BUILD_DIR, BUILD_TYPE, JOBS,
                       MODULE_DEPS_STRICT_HEADERS, MODULE_DEPS_USE_CCACHE,
                       MODULE_DEPS_ARCH, MODULE_DEPS_VARIANT, ECLIPSE_DIR,
                       CMAKE_MIN_VERSION (default: 3.20)
EOF
}

CLEAN=0
RUN_TEST=1
TEST_ONLY=0
FT_ONLY=0
WITH_FT=0
COVERAGE=0
FRAMEWORK=0
EXAMPLE="${MODULE_DEPS_EXAMPLE:-simple1}"
ARCH="${MODULE_DEPS_ARCH:-}"
VARIANT="${MODULE_DEPS_VARIANT:-}"
PRESET=""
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
    --example)    EXAMPLE="${2:?--example needs a value}"; shift 2 ;;
    --framework-tests) FRAMEWORK=1; shift ;;
    --arch)       ARCH="${2:?--arch needs a value}"; shift 2 ;;
    --variant)    VARIANT="${2:?--variant needs a value}"; shift 2 ;;
    --preset)     PRESET="${2:?--preset needs a value}"; shift 2 ;;
    --with-ft)    WITH_FT=1; shift ;;
    --coverage)   COVERAGE=1; VARIANT="coverage"; shift ;;
    --eclipse)    ECLIPSE=1; shift ;;
    --eclipse-dir) ECLIPSE=1; ECLIPSE_DIR="${2:?--eclipse-dir needs a value}"; shift 2 ;;
    -i|--install) INSTALL_DIR="${2:?--install needs a directory}"; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "build.sh: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ -n "${PRESET}" ]]; then
  case "${PRESET}" in
    x86_64-*|aarch64-*)
      ARCH="${PRESET%%-*}"
      VARIANT="${PRESET#*-}"
      if [[ "${VARIANT}" == "cross" ]]; then
        VARIANT="release"
      fi
      ;;
    *) echo "build.sh: unsupported preset '${PRESET}'" >&2; exit 2 ;;
  esac
fi

HOST_ARCH="$(uname -m)"
case "${HOST_ARCH}" in
  amd64|x86_64) HOST_ARCH="x86_64" ;;
  arm64|aarch64) HOST_ARCH="aarch64" ;;
esac
ARCH="${ARCH:-${HOST_ARCH}}"
VARIANT="${VARIANT:-release}"
if [[ "${FRAMEWORK}" == "1" ]]; then
  SOURCE_DIR="${ROOT}"
  BUILD_DIR="${ROOT}/build/framework/${EXAMPLE}/${ARCH}/${VARIANT}"
else
  SOURCE_DIR="${ROOT}/examples/${EXAMPLE}"
  BUILD_DIR="${ROOT}/build/${EXAMPLE}/${ARCH}/${VARIANT}"
fi
CROSS=0
TOOLCHAIN=""
if [[ -n "${ARCH}" && "${ARCH}" != "${HOST_ARCH}" ]]; then
  CROSS=1
  TOOLCHAIN="${ROOT}/cmake/toolchains/${ARCH}-linux-gnu.cmake"
  if [[ ! -f "${TOOLCHAIN}" ]]; then
    echo "build.sh: no toolchain for arch '${ARCH}': ${TOOLCHAIN}" >&2
    exit 2
  fi
fi

if [[ "${CLEAN}" == "1" ]]; then
  echo "==> Cleaning ${BUILD_DIR}"
  rm -rf "${BUILD_DIR}"
fi

case "${VARIANT}" in
  debug) BUILD_TYPE="Debug" ;;
  asan|tsan) BUILD_TYPE="RelWithDebInfo" ;;
  coverage) BUILD_TYPE="Debug" ;;
esac

if [[ "${CROSS}" == "1" && "${WITH_FT}" != "1" ]]; then
  echo "==> Cross build: functional tests disabled (use --with-ft + MODULE_DEPS_EMULATOR to run them)"
  MODULE_DEPS_ENABLE_FT=OFF
  RUN_TEST=0
fi

if [[ "${TEST_ONLY}" == "0" ]]; then
  _CMAKE_ARGS=(
    -DCMAKE_BUILD_TYPE="${BUILD_TYPE}"
    -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
    -DMODULE_DEPS_STRICT_HEADERS="${STRICT}"
    -DMODULE_DEPS_USE_CCACHE="${CCACHE_OPT}"
  )
  if [[ "${FRAMEWORK}" == "1" ]]; then
    _CMAKE_ARGS+=("-DMODULE_DEPS_BUILD_TESTS=ON" "-DMODULE_DEPS_EXAMPLE=${EXAMPLE}")
  fi
  if [[ -n "${ARCH}" ]]; then
    _CMAKE_ARGS+=("-DMODULE_DEPS_TARGET_ARCH=${ARCH}")
  fi
  if [[ -n "${VARIANT}" ]]; then
    _CMAKE_ARGS+=("-DMODULE_DEPS_VARIANT=${VARIANT}")
  fi
  if [[ "${MODULE_DEPS_ENABLE_FT:-}" == "OFF" ]]; then
    _CMAKE_ARGS+=("-DMODULE_DEPS_ENABLE_FT=OFF")
  fi
  if [[ "${CROSS}" == "1" ]]; then
    _CMAKE_ARGS+=("-DCMAKE_TOOLCHAIN_FILE=${TOOLCHAIN}")
  fi
  if [[ -n "${MODULE_DEPS_EMULATOR:-}" ]]; then
    _CMAKE_ARGS+=("-DMODULE_DEPS_EMULATOR=${MODULE_DEPS_EMULATOR}")
  fi
  echo "==> Configure (arch: ${ARCH:-native}, variant: ${VARIANT:-default}, build type: ${BUILD_TYPE}, strict headers: ${STRICT}, ccache: ${CCACHE_OPT})"
  cmake -S "${SOURCE_DIR}" -B "${BUILD_DIR}" "${_CMAKE_ARGS[@]}"
  echo "==> Build (jobs: ${JOBS})"
  cmake --build "${BUILD_DIR}" -j "${JOBS}"
fi

if [[ "${RUN_TEST}" == "1" && "${COVERAGE}" != "1" ]]; then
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
    -DSOURCE_DIR="${ROOT}/examples/${EXAMPLE}" \
    -DBUILD_DIR="${BUILD_DIR}" \
    -DPROJECT_DIR="${ECLIPSE_DIR}" \
    -DNAME="${EXAMPLE}" \
    -DCXX="${_cxx}" \
    -DCC="${_cc}" \
    -DBUILD_ARGUMENTS="--build ${BUILD_DIR} -j ${JOBS}" \
    -P "${ROOT}/scripts/gen_eclipse.cmake"
fi

if [[ "${COVERAGE}" == "1" ]]; then
  _cov_args=(--no-build --example "${EXAMPLE}" --build-dir "${BUILD_DIR}")
  if [[ "${RUN_TEST}" != "1" ]]; then
    _cov_args+=(--no-tests)
  fi
  "${ROOT}/scripts/coverage.sh" "${_cov_args[@]}"
fi

if [[ -n "${INSTALL_DIR}" ]]; then
  echo "==> Install -> ${INSTALL_DIR}"
  cmake --install "${BUILD_DIR}" --prefix "${INSTALL_DIR}"
fi

if [[ -x "${BUILD_DIR}/code_bin_b1" ]]; then
  echo "==> Done. Run: ${BUILD_DIR}/code_bin_b1"
elif [[ -x "${BUILD_DIR}/code_app" ]]; then
  echo "==> Done. Run: ${BUILD_DIR}/code_app"
else
  echo "==> Done."
fi

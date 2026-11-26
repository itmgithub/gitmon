#!/usr/bin/env bash
#
# build-libgit2.sh
# gitmon
#
# Builds libgit2 together with its SSH dependencies (libssh2 + OpenSSL's
# libcrypto) as a single static library per platform slice and packages the
# result as `Clibgit2.xcframework`, which the local Swift package
# `Packages/gitmonKit` consumes as a binary target.
#
#   * HTTPS transport : Apple SecureTransport (uses the iOS system trust store)
#   * SSH transport   : libssh2, crypto backend OpenSSL (supports RSA, ECDSA,
#                       Ed25519 and passphrase protected PEM/OpenSSH keys)
#   * zlib / regex    : libgit2's bundled implementations
#
# Security patches: libssh2 1.11.1 is the newest release, but several CVEs
# (2025/2026) are only fixed on libssh2's master branch. The backports that
# Debian maintains for 1.11.1 (package 1.11.1-6) are kept in
# `Scripts/patches/libssh2-<version>/` and applied in file name order after
# the official release tarball is unpacked. Remove the folder when a libssh2
# release contains the fixes. See Scripts/patches/README.md.
#
# Requirements: Xcode command line tools, cmake (>= 3.16) and perl.
#   brew install cmake
#
# Usage:
#   Scripts/build-libgit2.sh            # build if the xcframework is missing
#   Scripts/build-libgit2.sh --force    # always rebuild (keeps the downloads)
#
set -euo pipefail

# ----------------------------------------------------------------------------
# Configuration
# ----------------------------------------------------------------------------
OPENSSL_VERSION="3.5.9"
LIBSSH2_VERSION="1.11.1"
LIBSSH2_PATCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/patches/libssh2-${LIBSSH2_VERSION}"
LIBGIT2_VERSION="1.9.7"
IOS_MIN_VERSION="18.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${ROOT_DIR}/Packages/gitmonKit/Frameworks"
XCFRAMEWORK="${OUTPUT_DIR}/Clibgit2.xcframework"
WORK_DIR="${LIBGIT2_BUILD_DIR:-${ROOT_DIR}/.build-libgit2}"
JOBS="$(sysctl -n hw.ncpu)"

# Each slice: "<sdk> <arch> <openssl-target>"
SLICES=(
  "iphoneos arm64 ios64-xcrun"
  "iphonesimulator arm64 iossimulator-arm64-xcrun"
)

if [[ -d "${XCFRAMEWORK}" && "${1:-}" != "--force" ]]; then
  echo "Clibgit2.xcframework already exists. Use --force to rebuild."
  exit 0
fi
if [[ "${1:-}" == "--force" ]]; then
  # Rebuild every library, so changed versions or patches are picked up.
  # Unpacked sources are removed too, they are re-extracted (and patched)
  # from the downloaded tarballs.
  rm -rf "${WORK_DIR}/build" "${WORK_DIR}/install" "${WORK_DIR}/dist"
  rm -rf "${WORK_DIR}/src/openssl" "${WORK_DIR}/src/libssh2" "${WORK_DIR}/src/libgit2"
fi

command -v cmake >/dev/null || { echo "error: cmake not found (brew install cmake)"; exit 1; }

mkdir -p "${WORK_DIR}/src" "${OUTPUT_DIR}"

# ----------------------------------------------------------------------------
# Download sources
# ----------------------------------------------------------------------------
fetch() { # <url> <directory-name>
  local url="$1" name="$2"
  # The tarball is named after the URL, which contains the version, so a
  # version change always downloads the new release.
  local tarball="${WORK_DIR}/src/${name}-$(basename "${url}")"
  if [[ ! -d "${WORK_DIR}/src/${name}" ]]; then
    if [[ ! -f "${tarball}" ]]; then
      echo "==> Downloading ${name}"
      curl -fsSL "${url}" -o "${tarball}"
    fi
    mkdir -p "${WORK_DIR}/src/${name}"
    tar -xzf "${tarball}" -C "${WORK_DIR}/src/${name}" --strip-components 1
  fi
}

apply_patches() { # <patch-directory> <directory-name>
  local patches="$1" name="$2" source="${WORK_DIR}/src/$2"
  [[ -d "${patches}" ]] || return 0
  [[ -f "${source}/.gitmon-patched" ]] && return 0
  local patch
  for patch in "${patches}"/*.patch; do
    echo "==> Patching ${name}: $(basename "${patch}")"
    patch -d "${source}" -p1 --forward --quiet < "${patch}" \
      || { echo "error: ${patch} does not apply to ${name}"; exit 1; }
  done
  touch "${source}/.gitmon-patched"
}

fetch "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz" "openssl"
fetch "https://github.com/libssh2/libssh2/releases/download/libssh2-${LIBSSH2_VERSION}/libssh2-${LIBSSH2_VERSION}.tar.gz" "libssh2"
fetch "https://github.com/libgit2/libgit2/archive/refs/tags/v${LIBGIT2_VERSION}.tar.gz" "libgit2"

apply_patches "${LIBSSH2_PATCH_DIR}" "libssh2"

# ----------------------------------------------------------------------------
# Build helpers
# ----------------------------------------------------------------------------
build_openssl() { # <sdk> <arch> <target> <prefix>
  local sdk="$1" arch="$2" target="$3" prefix="$4"
  local build="${WORK_DIR}/build/${sdk}-${arch}/openssl"
  [[ -f "${prefix}/lib/libcrypto.a" ]] && return
  echo "==> OpenSSL ${OPENSSL_VERSION} (${sdk}/${arch})"
  rm -rf "${build}" && mkdir -p "${build}"
  (
    cd "${build}"
    local min_flag="-mios-version-min=${IOS_MIN_VERSION}"
    [[ "${sdk}" == "iphonesimulator" ]] && min_flag="-mios-simulator-version-min=${IOS_MIN_VERSION}"
    "${WORK_DIR}/src/openssl/Configure" "${target}" \
      no-shared no-tests no-apps no-docs no-engine no-async no-dso \
      --prefix="${prefix}" --libdir=lib "${min_flag}" >/dev/null
    make -j"${JOBS}" build_libs >/dev/null
    make install_dev >/dev/null
  )
}

cmake_common() { # <sdk> <arch>
  echo -DCMAKE_SYSTEM_NAME=iOS \
       -DCMAKE_OSX_SYSROOT="$1" \
       -DCMAKE_OSX_ARCHITECTURES="$2" \
       -DCMAKE_OSX_DEPLOYMENT_TARGET="${IOS_MIN_VERSION}" \
       -DCMAKE_BUILD_TYPE=Release \
       -DBUILD_SHARED_LIBS=OFF \
       -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=BOTH \
       -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH \
       -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=BOTH \
       -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY
}

build_libssh2() { # <sdk> <arch> <prefix>
  local sdk="$1" arch="$2" prefix="$3"
  local build="${WORK_DIR}/build/${sdk}-${arch}/libssh2"
  [[ -f "${prefix}/lib/libssh2.a" ]] && return
  echo "==> libssh2 ${LIBSSH2_VERSION} (${sdk}/${arch})"
  rm -rf "${build}"
  # shellcheck disable=SC2046
  cmake -S "${WORK_DIR}/src/libssh2" -B "${build}" $(cmake_common "${sdk}" "${arch}") \
    -DCMAKE_INSTALL_PREFIX="${prefix}" \
    -DCMAKE_PREFIX_PATH="${prefix}" \
    -DCRYPTO_BACKEND=OpenSSL \
    -DOPENSSL_ROOT_DIR="${prefix}" \
    -DOPENSSL_USE_STATIC_LIBS=TRUE \
    -DBUILD_EXAMPLES=OFF -DBUILD_TESTING=OFF \
    -DENABLE_ZLIB_COMPRESSION=OFF >/dev/null
  cmake --build "${build}" --target install -j"${JOBS}" >/dev/null
}

build_libgit2() { # <sdk> <arch> <prefix>
  local sdk="$1" arch="$2" prefix="$3"
  local build="${WORK_DIR}/build/${sdk}-${arch}/libgit2"
  [[ -f "${prefix}/lib/libgit2.a" ]] && return
  echo "==> libgit2 ${LIBGIT2_VERSION} (${sdk}/${arch})"
  rm -rf "${build}"
  # HAVE_LIBSSH2_MEMORY_CREDENTIALS is pre-seeded because the configure check
  # cannot link a test executable against the static libssh2 when cross
  # compiling. libssh2 >= 1.9 with OpenSSL always provides this API, and the
  # app needs it to authenticate with keys that never touch the file system.
  # shellcheck disable=SC2046
  cmake -S "${WORK_DIR}/src/libgit2" -B "${build}" $(cmake_common "${sdk}" "${arch}") \
    -DCMAKE_INSTALL_PREFIX="${prefix}" \
    -DCMAKE_PREFIX_PATH="${prefix}" \
    -DLIBSSH2_INCLUDE_DIR="${prefix}/include" \
    -DLIBSSH2_LIBRARY="${prefix}/lib/libssh2.a" \
    -DHAVE_LIBSSH2_MEMORY_CREDENTIALS=1 \
    -DUSE_SSH=libssh2 \
    -DUSE_HTTPS=SecureTransport \
    -DUSE_SHA1=CollisionDetection \
    -DUSE_BUNDLED_ZLIB=ON \
    -DREGEX_BACKEND=builtin \
    -DUSE_HTTP_PARSER=builtin \
    -DUSE_NTLMCLIENT=OFF \
    -DUSE_GSSAPI=OFF \
    -DBUILD_TESTS=OFF -DBUILD_CLI=OFF -DBUILD_EXAMPLES=OFF -DBUILD_FUZZERS=OFF >/dev/null
  grep -q "GIT_SSH_LIBSSH2_MEMORY_CREDENTIALS 1" "${build}/gen_headers/git2_features.h" \
    || { echo "error: libgit2 was configured without libssh2 memory credentials"; exit 1; }
  cmake --build "${build}" --target install -j"${JOBS}" >/dev/null
}

# ----------------------------------------------------------------------------
# Build all slices
# ----------------------------------------------------------------------------
XCF_ARGS=()
for slice in "${SLICES[@]}"; do
  read -r sdk arch ossl_target <<<"${slice}"
  prefix="${WORK_DIR}/install/${sdk}-${arch}"
  mkdir -p "${prefix}"

  build_openssl "${sdk}" "${arch}" "${ossl_target}" "${prefix}"
  build_libssh2 "${sdk}" "${arch}" "${prefix}"
  build_libgit2 "${sdk}" "${arch}" "${prefix}"

  # Merge everything into one static archive so consumers link a single lib.
  dist="${WORK_DIR}/dist/${sdk}-${arch}"
  rm -rf "${dist}" && mkdir -p "${dist}/Headers"
  libtool -static -no_warning_for_no_symbols -o "${dist}/libgit2.a" \
    "${prefix}/lib/libgit2.a" "${prefix}/lib/libssh2.a" "${prefix}/lib/libcrypto.a"
  cp -R "${prefix}/include/git2" "${prefix}/include/git2.h" "${dist}/Headers/"
  cat > "${dist}/Headers/module.modulemap" <<'EOF'
module Clibgit2 {
    header "git2.h"
    export *
    link "iconv"
    link framework "CoreFoundation"
    link framework "Security"
}
EOF
  XCF_ARGS+=(-library "${dist}/libgit2.a" -headers "${dist}/Headers")
done

echo "==> Creating Clibgit2.xcframework"
rm -rf "${XCFRAMEWORK}"
xcodebuild -create-xcframework "${XCF_ARGS[@]}" -output "${XCFRAMEWORK}" >/dev/null
echo "Done: ${XCFRAMEWORK}"

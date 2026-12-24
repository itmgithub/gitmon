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

# SHA-256 of the release tarballs. A download that differs is refused, so a
# changed or tampered archive never ends up in the app. When raising a
# version, take the checksum from the project (OpenSSL publishes a .sha256
# next to the tarball) or compare two independent downloads.
OPENSSL_SHA256="603f5602e2eef00d77fbd429d34dcd5822bb301757a1bc9cdb24c670f1eb859a"
LIBSSH2_SHA256="d9ec76cbe34db98eec3539fe2c899d26b0c837cb3eb466a56b0f109cabf658f7"
LIBGIT2_SHA256="1a4fbe7589e814777ae76b64734ad80f4ecad22cd33a22682a2aaea4ae5375e7"
IOS_MIN_VERSION="18.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${ROOT_DIR}/Packages/gitmonKit/Frameworks"
XCFRAMEWORK="${OUTPUT_DIR}/Clibgit2.xcframework"
WORK_DIR="${LIBGIT2_BUILD_DIR:-${ROOT_DIR}/.build-libgit2}"
JOBS="$(sysctl -n hw.ncpu)"

# shellcheck source=lib/sources.sh
source "${ROOT_DIR}/Scripts/lib/sources.sh"
# shellcheck source=lib/builders.sh
source "${ROOT_DIR}/Scripts/lib/builders.sh"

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
fetch "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz" "openssl" "${OPENSSL_SHA256}"
fetch "https://github.com/libssh2/libssh2/releases/download/libssh2-${LIBSSH2_VERSION}/libssh2-${LIBSSH2_VERSION}.tar.gz" "libssh2" "${LIBSSH2_SHA256}"
fetch "https://github.com/libgit2/libgit2/archive/refs/tags/v${LIBGIT2_VERSION}.tar.gz" "libgit2" "${LIBGIT2_SHA256}"

apply_patches "${LIBSSH2_PATCH_DIR}" "libssh2"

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

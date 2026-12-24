#
# builders.sh
# gitmon
#
# Builds OpenSSL, libssh2 and libgit2 for one platform slice.
# Sourced by build-libgit2.sh, which sets the variables used here.
#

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

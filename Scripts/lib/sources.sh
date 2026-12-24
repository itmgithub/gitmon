#
# sources.sh
# gitmon
#
# Downloads, verifies, unpacks and patches the library sources.
# Sourced by build-libgit2.sh, which sets the variables used here.
#

verify() { # <file> <sha256>
  local actual
  actual="$(shasum -a 256 "$1" | cut -d ' ' -f 1)"
  if [[ "${actual}" != "$2" ]]; then
    echo "error: checksum of $1 is ${actual}, expected $2" >&2
    exit 1
  fi
}

fetch() { # <url> <directory-name> <sha256>
  local url="$1" name="$2" sha256="$3"
  # The tarball is named after the URL, which contains the version, so a
  # version change always downloads the new release.
  local tarball="${WORK_DIR}/src/${name}-$(basename "${url}")"
  if [[ ! -d "${WORK_DIR}/src/${name}" ]]; then
    if [[ ! -f "${tarball}" ]]; then
      echo "==> Downloading ${name}"
      curl -fsSL "${url}" -o "${tarball}"
    fi
    verify "${tarball}" "${sha256}"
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

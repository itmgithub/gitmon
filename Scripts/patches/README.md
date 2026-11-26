# Patches for third party libraries

`Scripts/build-libgit2.sh` applies the patches in `<library>-<version>/` to
the official release tarball of that library, in file name order, before
building it. A folder only applies to the exact version in its name, so the
patches stop being used automatically when the version changes.

## libssh2-1.11.1

libssh2 1.11.1 (October 2024) is the newest release. The fixes for the CVEs
below are only on libssh2's master branch; a 1.11.2 release has been
requested ([libssh2#1925](https://github.com/libssh2/libssh2/issues/1925))
but has no date yet.

The patches are Debian's backports of those fixes to 1.11.1, taken
unchanged from the Debian source package **libssh2 1.11.1-6**
(15 August 2026, `libssh2_1.11.1-6.debian.tar.xz`, SHA-256
`458237338c295ff7679bc76b00a82ae2c2501e647d107166f9e3fafbb6dd388a`,
which matches the checksum in Debian's `.dsc`). Only the numeric prefix was
added to fix the order (Debian's `series` order). Debian's packaging patches
(pkg-config, man page) are not included.

| File | CVE | Upstream fix |
|---|---|---|
| `01-CVE-2026-7598.patch` | CVE-2026-7598: integer overflow in `userauth_password` | 256d04b |
| `02-CVE-2025-15661.patch` | CVE-2025-15661: out-of-bounds read in SFTP symlink handling | 2dae302 |
| `03-CVE-2026-55199.patch` | CVE-2026-55199: infinite loop while parsing pre-authentication data | 1762685 |
| `04-CVE-2026-55200.patch` | CVE-2026-55200: missing bounds check on the packet length (critical) | 97acf3d |
| `05-libssh-unconst-backport.patch` | Helper macro needed by the CVE-2025-15661 fix | 606c102 |
| `06-CVE-2026-66032.patch` … `09-CVE-2026-66035.patch` | CVE-2026-66032 to CVE-2026-66035 | 5e47761, a2ed82d, a13bb6c, 42e33d8 |
| `10-CVE-2026-58050.patch` | CVE-2026-58050 | 3449752 |
| `11-CVE-2026-58051.patch` | CVE-2026-58051 | a9758da |

**When libssh2 1.11.2 (or later) is released:** check its release notes for
these CVEs, raise `LIBSSH2_VERSION` in the build script, delete this folder
and the table above, update the version in
`gitmon/Features/Settings/ThirdPartyLibrary.swift` and the license text, and
rebuild with `Scripts/build-libgit2.sh --force`.

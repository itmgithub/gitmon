//
//  ThirdPartyLibrary.swift
//  gitmon
//
//  The third party libraries linked into the app, shown under Settings →
//  About → Third party dependencies.
//
//  The versions of libssh2 and OpenSSL must match `Scripts/build-libgit2.sh`;
//  the libgit2 version is read from the linked library at runtime. The
//  license texts in `Resources/Licenses/` belong to exactly these versions:
//  refresh them when a version changes (see DEVELOPER.md).
//

import Foundation
import GitKit

/// A library that is compiled into the app.
struct ThirdPartyLibrary: Identifiable, Hashable {
    let name: String
    let version: String
    /// SPDX style license name, never translated.
    let license: String
    /// Localization key of a one-line description of what the app uses it for.
    let purposeKey: String
    let website: URL
    /// Name (without `.txt`) of the license file in `Resources/Licenses/`.
    let licenseFile: String

    var id: String { name }

    /// The full license text from the app bundle.
    var licenseText: String {
        guard let url = Bundle.main.url(forResource: licenseFile, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return license }
        return text
    }

    /// All libraries, in the order they are layered (libgit2 uses libssh2,
    /// libssh2 uses OpenSSL).
    static let all: [ThirdPartyLibrary] = [
        ThirdPartyLibrary(
            name: "libgit2",
            version: LibGit2Engine.libraryVersion,
            license: "GPL-2.0 with linking exception",
            purposeKey: "thirdParty.libgit2.purpose",
            website: URL(string: "https://libgit2.org")!,
            licenseFile: "libgit2"
        ),
        ThirdPartyLibrary(
            name: "libssh2",
            // Release 1.11.1 plus the CVE fixes in Scripts/patches/libssh2-1.11.1.
            version: "1.11.1 + security patches",
            license: "BSD-3-Clause",
            purposeKey: "thirdParty.libssh2.purpose",
            website: URL(string: "https://libssh2.org")!,
            licenseFile: "libssh2"
        ),
        ThirdPartyLibrary(
            name: "OpenSSL (libcrypto)",
            version: "3.5.9",
            license: "Apache-2.0",
            purposeKey: "thirdParty.openssl.purpose",
            website: URL(string: "https://openssl-library.org")!,
            licenseFile: "OpenSSL"
        ),
    ]
}

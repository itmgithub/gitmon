//
//  AppBrand.swift
//  gitmon
//

import Foundation

/// Brand texts and app identity that are never translated.
enum AppBrand {
    /// The app name as shown to the user.
    static let name = "GITmon"

    /// The descriptive name of the app. Always in English, in every language.
    static let tagline = "GIT - In the middle of nowhere"

    /// Developer shown on the About section of the settings.
    static let developerName = "Mark Feenstra"

    /// Copyright line shown on the About section of the settings.
    static let copyright = "(C)2026 (Nobody Owns The Mess Intentionally)"

    /// Contact address shown on the About section of the settings.
    static let developerEmail = "gitmon@notmi.nl"

    /// SPDX name of the app's own license (`LICENSE.txt` in the repository root).
    static let license = "BSD-3-Clause"

    /// Full text of the app's license. `LICENSE.txt` in the repository root is
    /// a resource of the app target, so it is bundled as is.
    static var licenseText: String {
        guard let url = Bundle.main.url(forResource: "LICENSE", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return license }
        return text
    }
}

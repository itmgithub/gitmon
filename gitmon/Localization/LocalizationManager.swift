//
//  LocalizationManager.swift
//  gitmon
//
//  In-app language selection.
//
//  iOS normally picks an app's language from the system settings. GITmon
//  additionally lets the user choose the language on its settings page, so all
//  user facing strings are looked up through this manager instead of the
//  default `Bundle.main` lookup:
//
//  * `.system` follows the iPhone's preferred languages and falls back to
//    English when none of them is supported.
//  * `.english` / `.dutch` force a language, regardless of the system.
//
//  The manager is `@Observable`; views that read strings through `L10n`
//  re-render automatically when the language changes.
//

import Foundation
import Observation

/// Languages selectable in the settings.
enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case system
    case english = "en"
    case dutch = "nl"

    var id: String { rawValue }
}

@Observable
final class LocalizationManager {

    /// Shared instance used by the `L10n` facade.
    static let shared = LocalizationManager()

    /// Language codes for which the app ships translations.
    static let supportedLanguageCodes = ["en", "nl"]

    /// Language used when the system language is not supported.
    static let fallbackLanguageCode = "en"

    private static let defaultsKey = "selectedLanguage"

    private let defaults: UserDefaults
    private let preferredLanguages: () -> [String]

    /// The language chosen by the user (persisted).
    var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Self.defaultsKey)
            updateResolvedLanguage()
        }
    }

    /// The language code actually used (`en` or `nl`).
    private(set) var languageCode: String = LocalizationManager.fallbackLanguageCode

    /// Bundle of the active `.lproj` folder.
    @ObservationIgnored private var bundle: Bundle = .main
    @ObservationIgnored private var fallbackBundle: Bundle = .main

    init(defaults: UserDefaults = .standard, preferredLanguages: @escaping () -> [String] = { Locale.preferredLanguages }) {
        self.defaults = defaults
        self.preferredLanguages = preferredLanguages
        self.language = defaults.string(forKey: Self.defaultsKey).flatMap(AppLanguage.init(rawValue:)) ?? .system
        self.fallbackBundle = Self.bundle(for: Self.fallbackLanguageCode)
        updateResolvedLanguage()
    }

    /// Locale matching the active language, keeping the user's region so that
    /// dates and numbers keep their familiar format.
    var locale: Locale {
        var components = Locale.Components(locale: .current)
        components.languageComponents = Locale.Language.Components(identifier: languageCode)
        return Locale(components: components)
    }

    /// Looks up a translated string.
    func string(_ key: String) -> String {
        _ = languageCode // register observation, so views update on change
        let value = bundle.localizedString(forKey: key, value: "\u{0}", table: nil)
        if value != "\u{0}" { return value }
        return fallbackBundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// Looks up a translated format string and fills in `arguments`.
    func string(_ key: String, arguments: [CVarArg]) -> String {
        String(format: string(key), locale: locale, arguments: arguments)
    }

    /// The language that `.system` resolves to on this device.
    var systemLanguageCode: String {
        Self.resolve(preferredLanguages())
    }

    // MARK: - Private

    private func updateResolvedLanguage() {
        let code = language == .system ? systemLanguageCode : language.rawValue
        bundle = Self.bundle(for: code)
        languageCode = code
    }

    /// First supported language in the user's preference list, else English.
    static func resolve(_ preferred: [String]) -> String {
        for identifier in preferred {
            if let code = Locale(identifier: identifier).language.languageCode?.identifier,
               supportedLanguageCodes.contains(code) {
                return code
            }
        }
        return fallbackLanguageCode
    }

    private static func bundle(for code: String) -> Bundle {
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
}

/// Short-hand for translated strings: `Text(L10n.tr("repositories.title"))`.
enum L10n {
    /// Locale of the selected app language. `Date.formatted()` and friends use
    /// the *system* locale, so formatting must pass this locale explicitly.
    static var locale: Locale { LocalizationManager.shared.locale }

    static func tr(_ key: String) -> String {
        LocalizationManager.shared.string(key)
    }

    static func tr(_ key: String, _ arguments: CVarArg...) -> String {
        LocalizationManager.shared.string(key, arguments: arguments)
    }
}

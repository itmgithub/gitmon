//
//  SettingsView.swift
//  gitmon
//

import SwiftUI

/// Settings: app language, theme, syntax highlighting, and information about the app.
struct SettingsView: View {
    @Environment(LocalizationManager.self) private var localization
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppTheme.defaultsKey) private var theme: AppTheme = .system
    @AppStorage(SyntaxHighlighting.defaultsKey) private var highlightsSyntax = false

    var body: some View {
        @Bindable var localization = localization
        NavigationStack {
            Form {
                Section {
                    Picker(L10n.tr("settings.language"), selection: $localization.language) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(title(of: language)).tag(language)
                        }
                    }
                } header: {
                    Text(L10n.tr("settings.section.language"))
                } footer: {
                    Text(L10n.tr("settings.language.footer"))
                }

                Section(L10n.tr("settings.section.appearance")) {
                    Picker(L10n.tr("settings.theme"), selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                    }
                }

                Section {
                    Toggle(L10n.tr("settings.syntaxHighlighting"), isOn: $highlightsSyntax)
                } header: {
                    Text(L10n.tr("settings.section.files"))
                } footer: {
                    Text(L10n.tr("settings.syntaxHighlighting.footer"))
                }

                Section(L10n.tr("settings.section.about")) {
                    HStack(spacing: 12) {
                        Image(.gitmon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 44, height: 44)
                            .clipShape(.rect(cornerRadius: 10, style: .continuous))
                            .accessibilityHidden(true)
                        Text(verbatim: AppBrand.name).font(.headline)
                    }
                    LabeledContent(L10n.tr("settings.version"), value: AppVersion.displayString)
                    LabeledContent(L10n.tr("settings.developer"), value: AppBrand.developerName)
                    LabeledContent(L10n.tr("settings.copyright"), value: AppBrand.copyright)
                    LabeledContent(L10n.tr("settings.email")) {
                        if let url = URL(string: "mailto:\(AppBrand.developerEmail)") {
                            Link(AppBrand.developerEmail, destination: url)
                        }
                    }
                    NavigationLink {
                        LicenseView(title: L10n.tr("settings.license"), text: AppBrand.licenseText)
                    } label: {
                        LabeledContent(L10n.tr("settings.license"), value: AppBrand.license)
                    }
                    NavigationLink(L10n.tr("settings.thirdParty")) {
                        ThirdPartyLibrariesView()
                    }
                }
            }
            .navigationTitle(L10n.tr("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done")) { dismiss() }
                }
            }
        }
    }

    private func title(of language: AppLanguage) -> String {
        switch language {
        case .system:
            let systemName = Locale(identifier: localization.systemLanguageCode)
                .localizedString(forLanguageCode: localization.systemLanguageCode) ?? localization.systemLanguageCode
            return L10n.tr("settings.language.system", systemName)
        case .english:
            return "English"
        case .dutch:
            return "Nederlands"
        }
    }
}

#Preview {
    SettingsView()
        .previewEnvironment(AppDependencies.preview())
}

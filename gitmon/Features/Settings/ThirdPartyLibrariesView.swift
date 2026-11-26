//
//  ThirdPartyLibrariesView.swift
//  gitmon
//

import SwiftUI

/// The list of third party libraries; tapping one shows its license.
struct ThirdPartyLibrariesView: View {

    var body: some View {
        List {
            Section {
                ForEach(ThirdPartyLibrary.all) { library in
                    NavigationLink {
                        LicenseView(title: library.name, text: library.licenseText, website: library.website)
                    } label: {
                        LibraryRow(library: library)
                    }
                }
            } footer: {
                Text(L10n.tr("thirdParty.footer"))
            }
        }
        .navigationTitle(L10n.tr("settings.thirdParty"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One library: name and version, what it is used for, and its license.
private struct LibraryRow: View {
    let library: ThirdPartyLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: library.name)
                    .font(.headline)
                Spacer()
                Text(verbatim: library.version)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(L10n.tr(library.purposeKey))
                .font(.subheadline)
            Text(verbatim: library.license)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

/// A full license text, optionally with a link to the project's website.
/// Used for the app's own license and for each third party library.
struct LicenseView: View {
    let title: String
    let text: String
    var website: URL?

    var body: some View {
        // Uses the UIKit text view: the libgit2 license is ~1500 lines.
        LargeTextView(initialText: text, isEditable: false)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let website {
                    ToolbarItem(placement: .topBarTrailing) {
                        Link(destination: website) {
                            Label(L10n.tr("thirdParty.website"), systemImage: "safari")
                        }
                    }
                }
            }
    }
}

#Preview {
    NavigationStack { ThirdPartyLibrariesView() }
}

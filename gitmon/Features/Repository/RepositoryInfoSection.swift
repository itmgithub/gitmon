//
//  RepositoryInfoSection.swift
//  gitmon
//

import SwiftUI

/// The repository information above the file tree, in a section that can be
/// collapsed by tapping its header.
///
/// The section is expanded by default. Whether it is expanded is remembered
/// per repository (in `UserDefaults`, see ``expansionKey(for:)``), so each
/// repository opens the way the user left it.
struct RepositoryInfoSection: View {
    let session: RepositorySession

    @AppStorage private var isExpanded: Bool

    init(session: RepositorySession) {
        self.session = session
        _isExpanded = AppStorage(wrappedValue: true, Self.expansionKey(for: session.repositoryID))
    }

    /// `UserDefaults` key of the expanded state of one repository. Removed
    /// again when the repository is deleted.
    static func expansionKey(for repositoryID: UUID) -> String {
        "repositoryInfoExpanded.\(repositoryID.uuidString)"
    }

    var body: some View {
        Section {
            if isExpanded {
                RepositoryHeaderView(session: session)
            }
        } header: {
            Button {
                withAnimation { isExpanded.toggle() }
            } label: {
                HStack {
                    Text(L10n.tr("repository.info"))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                // The whole header is tappable, not just the text.
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(L10n.tr(isExpanded ? "common.expanded" : "common.collapsed"))
        }
    }
}

#Preview {
    let dependencies = PreviewData.dependencies()
    List {
        RepositoryInfoSection(session: PreviewData.session(in: dependencies))
    }
    .previewEnvironment(dependencies)
}

//
//  StatusBadge.swift
//  gitmon
//

import SwiftUI
import GitKit

/// Git status marker, for example **U** for an updated (modified) file.
///
/// Orange markers are not yet staged, green markers are staged for commit.
struct StatusBadge: View {
    let status: GitFileStatus

    var body: some View {
        Text(letter)
            .font(.caption.weight(.bold).monospaced())
            .foregroundStyle(color)
            .accessibilityLabel(accessibilityText)
    }

    private var change: GitChange? { status.effectiveChange }

    private var letter: String { change?.marker ?? "" }

    private var color: Color {
        if change == .conflicted { return .red }
        return status.hasUnstagedChanges ? .orange : .green
    }

    private var accessibilityText: String {
        change?.title ?? L10n.tr("status.unchanged")
    }
}

extension GitChange {
    /// One letter marker shown behind a file name, e.g. **U** for updated.
    var marker: String {
        switch self {
        case .modified, .typeChanged: "U"
        case .untracked: "N"
        case .added: "A"
        case .deleted: "D"
        case .renamed: "R"
        case .conflicted: "C"
        }
    }

    /// Localized name, also used as accessibility label of the marker.
    var title: String {
        switch self {
        case .modified, .typeChanged: L10n.tr("status.updated")
        case .untracked: L10n.tr("status.new")
        case .added: L10n.tr("status.added")
        case .deleted: L10n.tr("status.deleted")
        case .renamed: L10n.tr("status.renamed")
        case .conflicted: L10n.tr("status.conflicted")
        }
    }
}

#Preview {
    HStack {
        ForEach(PreviewGitEngine.statuses) { StatusBadge(status: $0) }
    }
}

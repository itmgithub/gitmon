//
//  GitActionsToolbar.swift
//  gitmon
//

import SwiftUI

/// Bottom toolbar with pull, push, add and commit.
struct GitActionsToolbar: ToolbarContent {
    let session: RepositorySession
    @Binding var showsCommit: Bool

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            Button {
                Task { await session.pull() }
            } label: {
                Label(L10n.tr("action.pull"), systemImage: "arrow.down.circle")
            }
            Spacer()
            Button {
                Task { await session.push() }
            } label: {
                Label(L10n.tr("action.push"), systemImage: "arrow.up.circle")
            }
            Spacer()
            Button {
                Task { await session.stageAll() }
            } label: {
                Label(L10n.tr("action.addAll"), systemImage: "plus.circle")
            }
            .disabled(!session.hasUnstagedChanges)
            Spacer()
            Button {
                showsCommit = true
            } label: {
                Label(L10n.tr("action.commit"), systemImage: "checkmark.circle")
            }
            .disabled(session.statuses.isEmpty)
        }
    }
}

#Preview {
    NavigationStack {
        Color.clear.toolbar { GitActionsToolbar(session: PreviewData.session(), showsCommit: .constant(false)) }
    }
}

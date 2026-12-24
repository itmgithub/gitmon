//
//  BranchesView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// The branches of a repository: tap one to switch to it, **+** creates one.
struct BranchesView: View {
    let session: RepositorySession

    @State private var asksName = false
    @State private var newName = ""

    var body: some View {
        List {
            Section {
                if session.localBranches.isEmpty {
                    Text(L10n.tr("header.noCommits")).foregroundStyle(.secondary)
                }
                ForEach(session.localBranches) { row(for: $0) }
            } header: {
                Text(L10n.tr("branches.local"))
            } footer: {
                if !session.statuses.isEmpty { Text(L10n.tr("branches.changesMove")) }
            }
            Section {
                if session.serverOnlyBranches.isEmpty {
                    Text(L10n.tr("branches.noneOnServer")).foregroundStyle(.secondary)
                }
                ForEach(session.serverOnlyBranches) { row(for: $0) }
            } header: {
                Text(L10n.tr("branches.server"))
            } footer: {
                Text(L10n.tr("branches.serverFooter"))
            }
        }
        .navigationTitle(L10n.tr("branches.title"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await session.fetch() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await session.fetch() }
                } label: {
                    Label(L10n.tr("branches.fetch"), systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newName = ""
                    asksName = true
                } label: {
                    Label(L10n.tr("branches.new"), systemImage: "plus")
                }
            }
        }
        .alert(L10n.tr("branches.new"), isPresented: $asksName) {
            TextField(L10n.tr("add.name"), text: $newName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(L10n.tr("add.create")) { Task { await session.createBranch(named: newName) } }
            Button(L10n.tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.tr("branches.new.message", session.info?.branch ?? L10n.tr("header.detached")))
        }
        .repositorySessionFeedback(session)
    }

    private func row(for branch: GitBranch) -> some View {
        Button {
            Task { await session.switchBranch(to: branch) }
        } label: {
            BranchRow(branch: branch)
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(branch.isCurrent ? .isSelected : [])
    }
}

/// One branch: name, last commit and how it differs from the server.
private struct BranchRow: View {
    let branch: GitBranch

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: branch.isRemote ? "cloud" : "arrow.triangle.branch")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(branch.name)
                    .fontWeight(branch.isCurrent ? .semibold : .regular)
                Text(branch.commit.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack {
                    if let sync { Text(sync) }
                    Spacer(minLength: 4)
                    Text(branch.commit.date.localized(date: .abbreviated, time: .omitted))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if branch.isCurrent {
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
    }

    private var sync: String? {
        if branch.isRemote { return nil }
        guard let upstream = branch.upstream else { return L10n.tr("branches.notPushed") }
        if branch.ahead == 0 && branch.behind == 0 { return L10n.tr("header.inSync", upstream) }
        return L10n.tr("header.aheadBehind", branch.ahead, branch.behind, upstream)
    }
}

#Preview {
    NavigationStack {
        BranchesView(session: PreviewData.session())
    }
}

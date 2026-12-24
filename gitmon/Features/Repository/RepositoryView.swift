//
//  RepositoryView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// Overview of one repository: information header + file tree of the root
/// directory, with the git actions in the bottom toolbar.
///
/// When the repository has not been cloned yet, the user is asked to clone.
struct RepositoryView: View {
    let session: RepositorySession
    @Environment(Router.self) private var router
    @State private var showsCommit = false
    @State private var showsEdit = false
    @State private var showsCopy = false
    @State private var confirmsForceClone = false

    var body: some View {
        Group {
            if session.hasWorkingCopy {
                FileBrowserList(session: session, path: "", showsHeader: true)
            } else {
                clonePrompt
            }
        }
        .navigationTitle(session.configuration.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if session.hasWorkingCopy {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.log(repositoryID: session.repositoryID)) {
                        Label(L10n.tr("log.title"), systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if session.hasWorkingCopy {
                        Button {
                            router.push(.branches(repositoryID: session.repositoryID))
                        } label: {
                            Label(L10n.tr("branches.title"), systemImage: "arrow.triangle.branch")
                        }
                        Divider()
                    }
                    Button {
                        showsEdit = true
                    } label: {
                        Label(L10n.tr("form.title.edit"), systemImage: "slider.horizontal.3")
                    }
                    Button {
                        showsCopy = true
                    } label: {
                        Label(L10n.tr("repositories.copy"), systemImage: "plus.square.on.square")
                    }
                    Button {
                        Task { await session.refresh() }
                    } label: {
                        Label(L10n.tr("repository.refresh"), systemImage: "arrow.clockwise")
                    }
                    // Pull to refresh needs a touch screen; on a Mac or with
                    // a keyboard, ⌘R does the same.
                    .keyboardShortcut("r")
                    if session.hasWorkingCopy {
                        Button(role: .destructive) {
                            confirmsForceClone = true
                        } label: {
                            Label(L10n.tr("forceClone.action"), systemImage: "arrow.counterclockwise")
                        }
                    }
                } label: {
                    Label(L10n.tr("repository.more"), systemImage: "ellipsis")
                }
            }
            if session.hasWorkingCopy {
                GitActionsToolbar(session: session, showsCommit: $showsCommit)
            }
        }
        .sheet(isPresented: $showsCommit) {
            CommitView(session: session)
        }
        .sheet(isPresented: $showsEdit, onDismiss: { Task { await session.refresh() } }) {
            NavigationStack { RepositoryFormView(configuration: session.configuration) }
        }
        .sheet(isPresented: $showsCopy) {
            NavigationStack { RepositoryFormView(copying: session.configuration) }
        }
        .confirmationDialog(L10n.tr("forceClone.title"), isPresented: $confirmsForceClone, titleVisibility: .visible) {
            Button(L10n.tr("forceClone.confirm"), role: .destructive) {
                Task { await session.forceClone() }
            }
        } message: {
            Text(forceCloneWarning)
        }
        .repositorySessionFeedback(session)
        .task { await session.refresh() }
    }

    /// Spells out what will be lost by a forced clone.
    private var forceCloneWarning: String {
        var parts = [L10n.tr("forceClone.message", session.configuration.remoteURL)]
        if !session.statuses.isEmpty {
            parts.append(L10n.tr("forceClone.lostChanges", session.statuses.count))
        }
        if let ahead = session.info?.ahead, ahead > 0 {
            parts.append(L10n.tr("forceClone.lostCommits", ahead))
        } else if session.info?.upstreamBranch == nil, session.info?.headCommit != nil {
            parts.append(L10n.tr("forceClone.noUpstream"))
        }
        let others = session.otherUnpushedBranches.map(\.name)
        if !others.isEmpty {
            parts.append(L10n.tr("forceClone.otherBranches", others.joined(separator: ", ")))
        }
        return parts.joined(separator: "\n\n")
    }

    /// Shown when there is no working copy yet.
    private var clonePrompt: some View {
        ContentUnavailableView {
            Label(L10n.tr("clone.title"), systemImage: "square.and.arrow.down.on.square")
        } description: {
            Text(L10n.tr("clone.message", session.configuration.remoteURL))
        } actions: {
            if session.operation == .cloning {
                VStack {
                    ProgressView(value: session.transferProgress?.fractionCompleted ?? 0)
                        .frame(width: 220)
                    Text(L10n.tr("operation.cloning"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Button {
                    Task { await session.clone() }
                } label: {
                    Label(L10n.tr("clone.action"), systemImage: "arrow.down.circle")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

#Preview {
    let dependencies = PreviewData.dependencies()
    NavigationStack {
        RepositoryView(session: PreviewData.session(in: dependencies))
    }
    .previewEnvironment(dependencies)
}

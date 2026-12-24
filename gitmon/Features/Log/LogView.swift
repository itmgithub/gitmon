//
//  LogView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// The commit history of the current branch (`git log`) or of all branches,
/// newest first. All branches come with a diagram that shows how they split
/// and merge.
///
/// Commits are loaded in pages while scrolling, so long histories open fast.
struct LogView: View {
    let session: RepositorySession

    @State private var model: LogModel

    init(session: RepositorySession) {
        self.session = session
        _model = State(initialValue: LogModel(session: session))
    }

    var body: some View {
        List {
            Picker(L10n.tr("log.scope"), selection: $model.scope) {
                Text(L10n.tr("log.scope.current")).tag(GitLogScope.currentBranch)
                Text(L10n.tr("log.scope.all")).tag(GitLogScope.allBranches)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            ForEach(model.commits) { commit in
                row(for: commit)
                    .onAppear { Task { await model.loadMore(after: commit) } }
            }
            if model.isLoading {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .overlay {
            if model.commits.isEmpty && !model.isLoading {
                if let errorMessage = model.errorMessage {
                    ContentUnavailableView(
                        L10n.tr("log.error"), systemImage: "exclamationmark.triangle", description: Text(errorMessage)
                    )
                } else {
                    ContentUnavailableView(L10n.tr("header.noCommits"), systemImage: "clock")
                }
            }
        }
        .navigationTitle(L10n.tr("log.title"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.reload() }
        .toolbar {
            // Pull to refresh needs a touch screen; on a Mac or with a
            // keyboard, the button and ⌘R do the same.
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model.reload() }
                } label: {
                    Label(L10n.tr("repository.refresh"), systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r")
            }
        }
        // Reload when a branch moves (commit, pull) while this screen exists.
        .task(id: LoadKey(scope: model.scope, head: session.info?.headCommit?.id, branches: session.branches)) {
            await model.reload()
        }
    }

    private struct LoadKey: Equatable {
        let scope: GitLogScope
        let head: String?
        let branches: [GitBranch]
    }

    private func row(for commit: GitCommitInfo) -> some View {
        let showsGraph = model.scope == .allBranches
        return NavigationLink(value: Route.commit(repositoryID: session.repositoryID, commit: commit)) {
            CommitRow(
                commit: commit, isHead: commit.id == session.info?.headCommit?.id,
                branches: showsGraph ? session.branches.filter { $0.commit.id == commit.id } : [],
                isCompact: showsGraph
            )
            .padding(.leading, showsGraph ? CommitGraphView.width(lanes: model.graphWidth) + 8 : 0)
            .padding(.vertical, showsGraph ? 8 : 0)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .leading) {
                if showsGraph, let graphRow = model.graphRows[commit.id] {
                    CommitGraphView(row: graphRow)
                        .frame(width: CommitGraphView.width(lanes: model.graphWidth))
                }
            }
        }
        // No space between the rows, so the lines of the diagram connect.
        .listRowInsets(showsGraph ? EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 16) : nil)
        .listRowSeparator(showsGraph ? .hidden : .automatic)
    }
}

#Preview {
    NavigationStack {
        LogView(session: PreviewData.session())
    }
}

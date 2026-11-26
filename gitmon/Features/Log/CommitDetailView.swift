//
//  CommitDetailView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// Details of one commit: message, id, author, date, parents and the files
/// it changed (compared to its first parent).
struct CommitDetailView: View {
    let session: RepositorySession
    let commit: GitCommitInfo

    @State private var changes: [GitCommitChange]?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section(L10n.tr("commit.message")) {
                Text(commit.message.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.callout)
                    .textSelection(.enabled)
            }

            Section(L10n.tr("log.details")) {
                LabeledContent(L10n.tr("header.commit")) {
                    Text(commit.id)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                LabeledContent(L10n.tr("header.author")) {
                    VStack(alignment: .trailing) {
                        Text(commit.authorName)
                        Text(commit.authorEmail).font(.caption).foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled)
                }
                LabeledContent(L10n.tr("header.date"), value: commit.date.localized(date: .complete, time: .standard))
                if !commit.parentIDs.isEmpty {
                    LabeledContent(L10n.tr("log.parents")) {
                        Text(commit.parentIDs.map { String($0.prefix(7)) }.joined(separator: ", "))
                            .monospaced()
                    }
                }
            }

            Section(L10n.tr("log.changedFiles")) {
                if let changes {
                    if changes.isEmpty {
                        Text(L10n.tr("log.noChanges")).foregroundStyle(.secondary)
                    }
                    ForEach(changes) { change in
                        ChangedFileRow(change: change)
                    }
                } else if let errorMessage {
                    Text(errorMessage).foregroundStyle(.secondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(commit.shortID)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                changes = try await session.changes(in: commit)
            } catch {
                errorMessage = ErrorPresentation(error).message
            }
        }
    }
}

/// A file changed by a commit, with its change marker.
private struct ChangedFileRow: View {
    let change: GitCommitChange

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(change.change.marker)
                .font(.caption.weight(.bold).monospaced())
                .foregroundStyle(color)
                .frame(width: 16)
                .accessibilityLabel(change.change.title)
            VStack(alignment: .leading, spacing: 2) {
                Text(change.path)
                    .font(.callout)
                    .lineLimit(2)
                    .truncationMode(.middle)
                if let oldPath = change.oldPath {
                    Text(L10n.tr("log.renamedFrom", oldPath))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var color: Color {
        switch change.change {
        case .added: .green
        case .deleted: .red
        default: .orange
        }
    }
}

//
//  CommitView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// Asks for the commit message (log entry) and shows what will be committed.
struct CommitView: View {
    let session: RepositorySession
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var stageAllChanges = true
    @FocusState private var messageFocused: Bool

    private var trimmedMessage: String {
        message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.tr("commit.message.placeholder"), text: $message, axis: .vertical)
                        .lineLimit(3...10)
                        .focused($messageFocused)
                } header: {
                    Text(L10n.tr("commit.message"))
                } footer: {
                    let signature = session.configuration.signature
                    Text(L10n.tr("commit.author", signature.name, signature.email))
                }

                if session.hasUnstagedChanges {
                    Section {
                        Toggle(L10n.tr("commit.stageAll"), isOn: $stageAllChanges)
                    } footer: {
                        Text(L10n.tr("commit.stageAll.footer"))
                    }
                }

                Section(L10n.tr("commit.changes")) {
                    ForEach(session.changes) { status in
                        HStack {
                            StatusBadge(status: status)
                                .frame(width: 18)
                            Text(status.path)
                                .font(.callout)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            if status.hasUnstagedChanges && !stageAllChanges {
                                Text(L10n.tr("commit.notStaged"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(L10n.tr("commit.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("action.commit")) {
                        Task {
                            let stagesAll = stageAllChanges && session.hasUnstagedChanges
                            if await session.commit(message: trimmedMessage, stageAllChanges: stagesAll) {
                                dismiss()
                            }
                        }
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(trimmedMessage.isEmpty || session.isBusy)
                }
            }
            .onAppear { messageFocused = true }
            .repositorySessionFeedback(session)
        }
    }
}

#Preview {
    CommitView(session: PreviewData.session())
}

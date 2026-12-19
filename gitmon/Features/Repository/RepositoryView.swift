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

// MARK: - Feedback (progress, alerts, notices)

extension View {
    /// Shows the session's progress overlay, error alerts and notices.
    func repositorySessionFeedback(_ session: RepositorySession) -> some View {
        modifier(RepositorySessionFeedback(session: session))
    }
}

private struct RepositorySessionFeedback: ViewModifier {
    @Bindable var session: RepositorySession
    /// Text of the passphrase prompt; never stored.
    @State private var passphrase = ""

    func body(content: Content) -> some View {
        content
            .disabled(session.isBusy)
            .overlay(alignment: .center) {
                // The first clone shows its progress in the clone prompt; a
                // forced clone (working copy present) uses the overlay.
                if let operation = session.operation, operation != .cloning || session.hasWorkingCopy {
                    OperationOverlay(operation: operation, progress: session.transferProgress)
                }
            }
            .overlay(alignment: .bottom) {
                if let notice = session.notice {
                    NoticeBanner(text: notice)
                        .task(id: notice) {
                            try? await Task.sleep(for: .seconds(2.5))
                            if session.notice == notice { session.notice = nil }
                        }
                }
            }
            .animation(.default, value: session.notice)
            .alert(
                L10n.tr("passphrase.title"),
                isPresented: Binding(get: { session.passphraseRequest != nil }, set: { _ in }),
                presenting: session.passphraseRequest
            ) { request in
                SecureField(L10n.tr("form.auth.passphraseShort"), text: $passphrase)
                Button(L10n.tr("passphrase.connect")) {
                    session.providePassphrase(passphrase)
                    passphrase = ""
                }
                Button(L10n.tr("common.cancel"), role: .cancel) {
                    session.cancelPassphraseRequest()
                    passphrase = ""
                }
            } message: { request in
                Text(L10n.tr(request.isRetry ? "passphrase.retry" : "passphrase.message", session.configuration.name))
            }
            .alert(
                session.alert?.title ?? "",
                isPresented: Binding(get: { session.alert != nil }, set: { if !$0 { session.alert = nil } }),
                presenting: session.alert
            ) { alert in
                if alert.offersHostKeyReset {
                    Button(L10n.tr("hostKey.trustNew"), role: .destructive) { session.resetTrustedHostKey() }
                    Button(L10n.tr("common.cancel"), role: .cancel) {}
                } else {
                    Button(L10n.tr("common.ok"), role: .cancel) {}
                }
            } message: { alert in
                Text(alert.message)
            }
    }
}

/// Progress indicator while a git operation runs.
private struct OperationOverlay: View {
    let operation: RepositorySession.Operation
    let progress: GitTransferProgress?

    var body: some View {
        VStack(spacing: 12) {
            if let progress, progress.totalObjects > 0 {
                ProgressView(value: progress.fractionCompleted)
                    .frame(width: 160)
            } else {
                ProgressView()
            }
            Text(title).font(.callout)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var title: String {
        switch operation {
        case .cloning: L10n.tr("operation.cloning")
        case .pulling: L10n.tr("operation.pulling")
        case .pushing: L10n.tr("operation.pushing")
        case .committing: L10n.tr("operation.committing")
        case .staging: L10n.tr("operation.staging")
        }
    }
}

/// Short confirmation at the bottom of the screen.
private struct NoticeBanner: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .padding(.bottom, 64)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

#Preview {
    let dependencies = PreviewData.dependencies()
    NavigationStack {
        RepositoryView(session: PreviewData.session(in: dependencies))
    }
    .previewEnvironment(dependencies)
}

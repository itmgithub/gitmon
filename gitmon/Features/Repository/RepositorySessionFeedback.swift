//
//  RepositorySessionFeedback.swift
//  gitmon
//
//  Feedback of a repository session: progress, alerts and notices.
//

import SwiftUI
import GitKit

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
                if let hostKey = alert.rejectedHostKey {
                    Button(L10n.tr("hostKey.trustNew"), role: .destructive) { session.trustHostKey(hostKey) }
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
        case .fetching: L10n.tr("operation.fetching")
        case .pulling: L10n.tr("operation.pulling")
        case .pushing: L10n.tr("operation.pushing")
        case .committing: L10n.tr("operation.committing")
        case .staging: L10n.tr("operation.staging")
        case .switching: L10n.tr("operation.switching")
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
    Color.clear.repositorySessionFeedback(PreviewData.session())
}

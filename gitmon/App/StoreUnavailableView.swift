//
//  StoreUnavailableView.swift
//  gitmon
//

import SwiftUI

/// Shown when the list of repositories cannot be read, instead of the
/// onboarding: adding a repository there would replace the unread list.
struct StoreUnavailableView: View {
    @Environment(RepositoryStore.self) private var store
    @State private var confirmsStartOver = false
    @State private var errorMessage: String?

    var body: some View {
        ContentUnavailableView {
            Label(L10n.tr("store.unreadable.title"), systemImage: "exclamationmark.triangle")
        } description: {
            Text(L10n.tr("store.unreadable.message"))
            if let message = errorMessage ?? store.loadError.map({ ErrorPresentation($0).message }) {
                Text(L10n.tr("error.details", message))
            }
        } actions: {
            Button(L10n.tr("store.unreadable.retry")) { store.load() }
                .buttonStyle(.borderedProminent)
            Button(L10n.tr("store.unreadable.startOver"), role: .destructive) { confirmsStartOver = true }
        }
        .confirmationDialog(
            L10n.tr("store.unreadable.startOver"), isPresented: $confirmsStartOver, titleVisibility: .visible
        ) {
            Button(L10n.tr("store.unreadable.startOver"), role: .destructive) {
                do { try store.startOver() } catch { errorMessage = ErrorPresentation(error).message }
            }
        } message: {
            Text(L10n.tr("store.unreadable.startOver.message"))
        }
    }
}

#Preview {
    StoreUnavailableView()
        .previewEnvironment(AppDependencies.preview())
}

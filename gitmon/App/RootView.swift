//
//  RootView.swift
//  gitmon
//

import SwiftUI

/// Shows the onboarding until a first repository is configured, then the
/// list of repositories. A list that cannot be read is reported.
struct RootView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(RepositoryStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.defaultsKey) private var theme: AppTheme = .system

    var body: some View {
        Group {
            if store.loadError != nil {
                StoreUnavailableView()
            } else if store.repositories.isEmpty {
                OnboardingView()
            } else {
                RepositoryListView()
            }
        }
        .background(ThemeApplier(theme: theme))
        // iOS may start the app while the device is locked, when the list is
        // not readable yet.
        .onChange(of: scenePhase) {
            if scenePhase == .active, store.loadError != nil { store.load() }
        }
        .task(id: store.loadError == nil) { await dependencies.secureEmbeddedPasswords() }
    }
}

#Preview {
    let dependencies = AppDependencies.preview()
    RootView()
        .environment(dependencies)
        .environment(dependencies.repositoryStore)
        .environment(dependencies.localization)
}

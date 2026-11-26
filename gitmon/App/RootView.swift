//
//  RootView.swift
//  gitmon
//

import SwiftUI

/// Shows the onboarding until a first repository is configured, then the
/// list of repositories.
struct RootView: View {
    @Environment(RepositoryStore.self) private var store

    var body: some View {
        if store.repositories.isEmpty {
            OnboardingView()
        } else {
            RepositoryListView()
        }
    }
}

#Preview {
    let dependencies = AppDependencies.preview()
    RootView()
        .environment(dependencies)
        .environment(dependencies.repositoryStore)
        .environment(dependencies.localization)
}

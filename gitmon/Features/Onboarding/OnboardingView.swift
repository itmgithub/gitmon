//
//  OnboardingView.swift
//  gitmon
//

import SwiftUI

/// First start: explains the app and asks for the first repository.
struct OnboardingView: View {
    @State private var showsSettings = false

    var body: some View {
        NavigationStack {
            RepositoryFormView(configuration: nil) {
                VStack(spacing: 12) {
                    // The app icon (vector asset), with the rounded corners iOS gives it.
                    Image(.gitmon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 88, height: 88)
                        .clipShape(.rect(cornerRadius: 20, style: .continuous))
                        .accessibilityHidden(true)
                    // Never translated, so `verbatim` keeps it out of the string catalog.
                    Text(verbatim: AppBrand.tagline)
                        .font(.title2.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(L10n.tr("onboarding.message"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            // Full-screen on iPad: a form across the whole width is hard to read.
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showsSettings = true
                    } label: {
                        Label(L10n.tr("settings.title"), systemImage: "gear")
                    }
                }
            }
            .sheet(isPresented: $showsSettings) {
                SettingsView()
            }
        }
    }
}

#Preview {
    OnboardingView()
        .previewEnvironment(AppDependencies.preview())
}

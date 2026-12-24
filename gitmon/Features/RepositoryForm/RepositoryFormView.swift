//
//  RepositoryFormView.swift
//  gitmon
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers
import GitKit

/// Form to add, edit or copy a repository configuration.
///
/// Used in the onboarding (with a welcome header) and as sheet from the
/// repository list and the repository screen.
struct RepositoryFormView<Header: View>: View {
    @Environment(AppDependencies.self) var dependencies
    @Environment(\.dismiss) var dismiss

    let purpose: RepositoryFormModel.Purpose
    let header: Header
    /// The onboarding shows the form full-screen without a cancel button.
    let isOnboarding: Bool

    @State private var model: RepositoryFormModel?
    @State var showsKeyImporter = false
    @State private var confirmsDelete = false
    @State var errorMessage: String?
    @State private var warnsUnchangedCopy = false

    init(configuration: RepositoryConfiguration?, @ViewBuilder header: () -> Header) {
        self.purpose = configuration.map { .edit($0) } ?? .add
        self.header = header()
        self.isOnboarding = true
    }

    var body: some View {
        Group {
            if let model {
                form(model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if model == nil {
                model = RepositoryFormModel(purpose: purpose, credentials: dependencies.credentialStore)
            }
        }
        .alert(
            L10n.tr("error.title"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .alert(L10n.tr("form.copy.unchanged.title"), isPresented: $warnsUnchangedCopy) {
            Button(L10n.tr("form.copy.unchanged.keepEditing"), role: .cancel) {}
            Button(L10n.tr("form.copy.unchanged.discard"), role: .destructive) { dismiss() }
        } message: {
            Text(L10n.tr("form.copy.unchanged.message"))
        }
    }

    // MARK: - Form

    private func form(_ model: RepositoryFormModel) -> some View {
        @Bindable var model = model
        return Form {
            if Header.self != EmptyView.self {
                Section { header }
                    .listRowBackground(Color.clear)
            }

            Section {
                TextField(L10n.tr("form.url.placeholder"), text: $model.remoteURL)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField(L10n.tr("form.name"), text: $model.name)
            } header: {
                Text(L10n.tr("form.section.repository"))
            } footer: {
                transportFooter(model)
            }

            if !model.availableMethods.isEmpty {
                authenticationSection(model)
            }

            Section {
                TextField(L10n.tr("form.author.name"), text: $model.authorName)
                    .textContentType(.name)
                TextField(L10n.tr("form.author.email"), text: $model.authorEmail)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text(L10n.tr("form.section.author"))
            } footer: {
                Text(L10n.tr("form.author.footer"))
            }

            Section {
                Button {
                    save(model)
                } label: {
                    Text(L10n.tr(isOnboarding && isAdding ? "form.saveAndContinue" : "common.save"))
                        .frame(maxWidth: .infinity)
                }
                .disabled(!model.canSave)
            } footer: {
                if let message = model.validationMessage {
                    Text(message).foregroundStyle(.orange)
                }
            }

            if case let .edit(configuration) = purpose, !isOnboarding {
                Section {
                    Button(role: .destructive) {
                        confirmsDelete = true
                    } label: {
                        Label(L10n.tr("repositories.delete.action"), systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                }
                .confirmationDialog(
                    L10n.tr("repositories.delete.title"),
                    isPresented: $confirmsDelete,
                    titleVisibility: .visible
                ) {
                    Button(L10n.tr("common.delete"), role: .destructive) { delete(configuration) }
                } message: {
                    Text(L10n.tr("repositories.delete.message", configuration.name))
                }
            }
        }
        .toolbar {
            if !isOnboarding {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel")) { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.tr("common.save")) { save(model) }
                    .keyboardShortcut("s")
                    .disabled(!model.canSave)
            }
        }
        .fileImporter(isPresented: $showsKeyImporter, allowedContentTypes: [.item]) { result in
            switch result {
            case let .success(url):
                do {
                    try model.importPrivateKey(from: url)
                } catch {
                    errorMessage = ErrorPresentation(error).message
                }
            case let .failure(error):
                errorMessage = ErrorPresentation(error).message
            }
        }
    }

    private func transportFooter(_ model: RepositoryFormModel) -> some View {
        Text(L10n.tr("form.url.hint"))
    }

    private func save(_ model: RepositoryFormModel) {
        if model.isUnchangedCopy {
            warnsUnchangedCopy = true
            return
        }
        do {
            let saved = try model.save(to: dependencies.repositoryStore, credentials: dependencies.credentialStore)
            if case let .edit(previous) = purpose, previous.remoteURL != saved.remoteURL {
                updateClone(of: saved)
            } else if !isOnboarding {
                dismiss()
            }
        } catch {
            errorMessage = ErrorPresentation(error).message
        }
    }

    private func delete(_ configuration: RepositoryConfiguration) {
        do {
            try dependencies.deleteRepository(configuration.id)
            dismiss()
        } catch {
            errorMessage = ErrorPresentation(error).message
        }
    }
}

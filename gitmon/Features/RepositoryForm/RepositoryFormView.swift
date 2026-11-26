//
//  RepositoryFormView.swift
//  gitmon
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers
import GitKit

/// Form to add or edit a repository configuration.
///
/// Used in the onboarding (with a welcome header) and as sheet from the
/// repository list.
struct RepositoryFormView<Header: View>: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss

    private let configuration: RepositoryConfiguration?
    private let header: Header
    /// The onboarding shows the form full-screen without a cancel button.
    private let isOnboarding: Bool

    @State private var model: RepositoryFormModel?
    @State private var showsKeyImporter = false
    @State private var confirmsDelete = false
    @State private var errorMessage: String?

    init(configuration: RepositoryConfiguration?, @ViewBuilder header: () -> Header) {
        self.configuration = configuration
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
        .navigationTitle(L10n.tr(configuration == nil ? "form.title.new" : "form.title.edit"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if model == nil {
                model = RepositoryFormModel(configuration: configuration, credentials: dependencies.credentialStore)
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
                    Text(L10n.tr(isOnboarding && configuration == nil ? "form.saveAndContinue" : "common.save"))
                        .frame(maxWidth: .infinity)
                }
                .disabled(!model.canSave)
            } footer: {
                if let message = model.validationMessage {
                    Text(message).foregroundStyle(.orange)
                }
            }

            if let configuration, !isOnboarding {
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
                    .disabled(!model.canSave)
            }
        }
        .fileImporter(isPresented: $showsKeyImporter, allowedContentTypes: [.item]) { result in
            switch result {
            case let .success(url):
                do {
                    try model.importPrivateKey(from: url)
                } catch {
                    errorMessage = Self.message(for: error)
                }
            case let .failure(error):
                errorMessage = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private func transportFooter(_ model: RepositoryFormModel) -> some View {
        switch model.transport {
        case .https: Label(L10n.tr("form.transport.https"), systemImage: "globe")
        case .ssh: Label(L10n.tr("form.transport.ssh"), systemImage: "lock.shield")
        case nil: Text(L10n.tr("form.url.hint"))
        }
    }

    private func authenticationSection(_ model: RepositoryFormModel) -> some View {
        @Bindable var model = model
        return Section {
            Picker(L10n.tr("form.auth.method"), selection: $model.authentication) {
                ForEach(model.availableMethods) { method in
                    Text(Self.title(of: method)).tag(method)
                }
            }
            .pickerStyle(.segmented)

            switch model.authentication {
            case .none:
                EmptyView()
            case .password:
                usernameField(model)
                SecureField(L10n.tr(model.transport == .https ? "form.auth.passwordOrToken" : "form.auth.password"), text: $model.password)
                    .textContentType(.password)
            case .sshKey:
                usernameField(model)
                privateKeyRows(model)
                Toggle(L10n.tr("form.auth.savePassphrase"), isOn: $model.savesPassphrase)
                if model.savesPassphrase {
                    SecureField(L10n.tr("form.auth.passphrase"), text: $model.passphrase)
                        .textContentType(.password)
                }
            }
        } header: {
            Text(L10n.tr("form.section.authentication"))
        } footer: {
            if model.authentication == .sshKey {
                Text(L10n.tr("form.auth.sshFooter") + "\n\n" + L10n.tr(model.savesPassphrase ? "form.auth.passphraseSaved" : "form.auth.passphraseAsked"))
            } else {
                Text(L10n.tr("form.auth.footer"))
            }
        }
    }

    private func usernameField(_ model: RepositoryFormModel) -> some View {
        @Bindable var model = model
        let placeholder = model.authentication == .sshKey
            ? L10n.tr("form.auth.usernameOptional", model.parsedURL?.user ?? "git")
            : L10n.tr("form.auth.username")
        return TextField(placeholder, text: $model.username)
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    @ViewBuilder
    private func privateKeyRows(_ model: RepositoryFormModel) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L10n.tr("form.key.label"))
            Spacer()
            if let info = model.keyInfo {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Self.title(of: info.format))
                        .foregroundStyle(.secondary)
                    if info.isEncrypted {
                        Label(L10n.tr("form.key.encrypted"), systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text(L10n.tr("form.key.none")).foregroundStyle(.secondary)
            }
        }
        Button {
            showsKeyImporter = true
        } label: {
            Label(L10n.tr("form.key.import"), systemImage: "doc.badge.plus")
        }
        Button {
            do {
                try model.usePrivateKey(UIPasteboard.general.string)
            } catch {
                errorMessage = Self.message(for: error)
            }
        } label: {
            Label(L10n.tr("form.key.paste"), systemImage: "doc.on.clipboard")
        }
        if model.keyInfo != nil {
            Button(role: .destructive) {
                model.privateKey = ""
                model.passphrase = ""
            } label: {
                Label(L10n.tr("form.key.remove"), systemImage: "trash")
            }
        }
    }

    private func save(_ model: RepositoryFormModel) {
        do {
            try model.save(to: dependencies.repositoryStore, credentials: dependencies.credentialStore)
            if !isOnboarding { dismiss() }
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

    private static func message(for error: Error) -> String {
        switch error as? RepositoryFormModel.FormError {
        case .emptyClipboard: L10n.tr("form.key.emptyClipboard")
        case .publicKeyInsteadOfPrivateKey: L10n.tr("form.key.publicKey")
        case .unreadableKeyFile: L10n.tr("form.key.unreadable")
        case .invalidPrivateKey, nil: L10n.tr("form.key.invalid")
        }
    }

    // MARK: - Titles

    private static func title(of method: RepositoryConfiguration.AuthenticationMethod) -> String {
        switch method {
        case .none: L10n.tr("form.auth.none")
        case .password: L10n.tr("form.auth.passwordMethod")
        case .sshKey: L10n.tr("form.auth.sshKey")
        }
    }

    private static func title(of format: SSHKeyInspector.Format) -> String {
        switch format {
        case .openSSH: "OpenSSH"
        case let .pem(type): type.isEmpty ? "PEM" : "PEM (\(type))"
        }
    }
}

extension RepositoryFormView where Header == EmptyView {
    /// Form without header, presented as sheet (has a cancel button).
    init(configuration: RepositoryConfiguration?) {
        self.configuration = configuration
        self.header = EmptyView()
        self.isOnboarding = false
    }
}

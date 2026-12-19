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
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss

    private let purpose: RepositoryFormModel.Purpose
    private let header: Header
    /// The onboarding shows the form full-screen without a cancel button.
    private let isOnboarding: Bool

    @State private var model: RepositoryFormModel?
    @State private var showsKeyImporter = false
    @State private var confirmsDelete = false
    @State private var errorMessage: String?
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

    private var title: String {
        switch purpose {
        case .add: L10n.tr("form.title.new")
        case .edit: L10n.tr("form.title.edit")
        case .copy: L10n.tr("form.title.copy")
        }
    }

    private var isAdding: Bool {
        if case .add = purpose { return true }
        return false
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
                    // No `.textContentType(.password)`: a key passphrase is not a
                    // website password, and AutoFill would silently fill in one.
                    SecureField(L10n.tr("form.auth.passphrase"), text: $model.passphrase)
                }
            }
        } header: {
            Text(L10n.tr("form.section.authentication"))
        } footer: {
            if model.authentication == .sshKey {
                Text(L10n.tr("form.auth.sshFooter") + "\n\n" + L10n.tr(model.savesPassphrase ? "form.auth.passphraseSaved" : "form.auth.passphraseAsked"))
            } else if model.transport == .ssh {
                Text(L10n.tr("form.auth.sshPasswordFooter"))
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
                errorMessage = ErrorPresentation(error).message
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
        if model.isUnchangedCopy {
            warnsUnchangedCopy = true
            return
        }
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
        self.purpose = configuration.map { .edit($0) } ?? .add
        self.header = EmptyView()
        self.isOnboarding = false
    }

    /// Form for a new repository that starts as a copy of `source`.
    init(copying source: RepositoryConfiguration) {
        self.purpose = .copy(of: source)
        self.header = EmptyView()
        self.isOnboarding = false
    }
}

#Preview("New") {
    NavigationStack { RepositoryFormView(configuration: nil) }
        .previewEnvironment(AppDependencies.preview())
}

#Preview("Edit") {
    NavigationStack { RepositoryFormView(configuration: PreviewData.repository) }
        .previewEnvironment(PreviewData.dependencies())
}

#Preview("Copy") {
    NavigationStack { RepositoryFormView(copying: PreviewData.repository) }
        .previewEnvironment(PreviewData.dependencies())
}

//
//  RepositoryFormView+Authentication.swift
//  gitmon
//
//  The sign-in section of the form: method, username, password and SSH key.
//

import SwiftUI
import UIKit
import GitKit

extension RepositoryFormView {

    func authenticationSection(_ model: RepositoryFormModel) -> some View {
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
            .disabled(model.sshUserInURL != nil)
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

//
//  ErrorPresentation.swift
//  gitmon
//

import Foundation
import GitKit
import ContentKit

/// Translates errors from all layers into localized, user friendly text.
///
/// Keeping this mapping in one place means the lower layers (GitKit,
/// ContentKit, services) stay free of UI strings.
struct ErrorPresentation {
    let title: String
    let message: String
    /// The key an SSH server presented instead of the trusted one.
    let rejectedHostKey: RepositoryConfiguration.TrustedHostKey?

    init(_ error: Error) {
        var hostKey: RepositoryConfiguration.TrustedHostKey?
        var title = L10n.tr("error.title")

        switch error {
        case let error as GitError:
            switch error {
            case .notARepository:
                message = L10n.tr("error.notARepository")
            case .authenticationRequired:
                message = L10n.tr("error.authenticationRequired")
            case .authenticationFailed:
                message = L10n.tr("error.authenticationFailed")
            case .unsupportedAuthentication:
                message = L10n.tr("error.unsupportedAuthentication")
            case let .invalidPrivateKey(detail):
                message = L10n.tr("error.invalidPrivateKey") + "\n\n" + L10n.tr("error.details", detail)
            case let .hostKeyRejected(host, fingerprint):
                // Without a fingerprint there is no key to trust.
                if fingerprint.hasPrefix("SHA256:") { hostKey = .init(host: host, fingerprint: fingerprint) }
                message = L10n.tr("error.hostKeyRejected", host, fingerprint)
            case let .insecureConnection(host):
                message = L10n.tr("error.insecureConnection", host)
            case let .redirectedToOtherServer(host):
                message = L10n.tr("error.redirectedToOtherServer", host)
            case .nothingToCommit:
                message = L10n.tr("error.nothingToCommit")
            case let .invalidBranchName(name):
                message = L10n.tr("error.invalidBranchName", name)
            case let .branchExists(name):
                message = L10n.tr("error.branchExists", name)
            case .mergeInProgress:
                message = L10n.tr("error.mergeInProgress")
            case .detachedHead:
                message = L10n.tr("error.detachedHead")
            case .noRemote:
                message = L10n.tr("error.noRemote")
            case let .mergeConflicts(paths):
                message = L10n.tr("error.mergeConflicts", paths.joined(separator: "\n"))
            case .localChangesWouldBeOverwritten:
                message = L10n.tr("error.localChanges")
            case let .pushRejected(reference, reason):
                message = L10n.tr("error.pushRejected", reference, reason)
            case let .network(failure, detail):
                title = L10n.tr("error.network.title")
                message = Self.message(for: failure) + "\n\n" + L10n.tr("error.details", detail)
            case let .libgit2(_, text):
                message = text
            }
        case RepositoryDeletionError.operationInProgress:
            message = L10n.tr("error.deleteWhileBusy")
        case RepositoryStoreError.notLoaded:
            message = L10n.tr("store.unreadable.message")
        case SessionError.missingPrivateKey:
            message = L10n.tr("error.missingPrivateKey")
        case let error as HexFormatter.ParseError:
            switch error {
            case let .invalidCharacter(character, position):
                message = L10n.tr("error.hex.invalidCharacter", String(character), position)
            case .oddNumberOfDigits:
                message = L10n.tr("error.hex.oddDigits")
            }
        case let error as WorkingCopyFiles.FileOperationError:
            switch error {
            case .invalidName: message = L10n.tr("error.file.invalidName")
            case let .alreadyExists(name): message = L10n.tr("error.file.exists", name)
            }
        case is KeychainError:
            message = L10n.tr("error.keychain")
        case let error as RepositoryFormModel.FormError:
            switch error {
            case .emptyClipboard: message = L10n.tr("form.key.emptyClipboard")
            case .publicKeyInsteadOfPrivateKey: message = L10n.tr("form.key.publicKey")
            case .unreadableKeyFile: message = L10n.tr("form.key.unreadable")
            case .invalidPrivateKey: message = L10n.tr("form.key.invalid")
            case .unchangedCopy: message = L10n.tr("form.copy.unchanged.message")
            }
        default:
            message = error.localizedDescription
        }
        rejectedHostKey = hostKey
        self.title = title
    }

    private static func message(for failure: NetworkFailure) -> String {
        switch failure {
        case .hostNotFound: L10n.tr("error.network.hostNotFound")
        case .connectionRefused: L10n.tr("error.network.refused")
        case .timedOut: L10n.tr("error.network.timedOut")
        case .offline: L10n.tr("error.network.offline")
        case .untrustedCertificate: L10n.tr("error.network.certificate")
        case .repositoryNotFound: L10n.tr("error.network.repositoryNotFound")
        case .httpStatus(404): L10n.tr("error.network.notFound")
        case let .httpStatus(status) where status >= 500: L10n.tr("error.network.serverError", status)
        case let .httpStatus(status): L10n.tr("error.network.httpStatus", status)
        case .other: L10n.tr("error.network.other")
        }
    }
}

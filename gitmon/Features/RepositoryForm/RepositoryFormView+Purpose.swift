//
//  RepositoryFormView+Purpose.swift
//  gitmon
//
//  How the form adapts to its purpose: adding, editing or copying.
//

import SwiftUI
import GitKit

extension RepositoryFormView {

    var title: String {
        switch purpose {
        case .add: L10n.tr("form.title.new")
        case .edit: L10n.tr("form.title.edit")
        case .copy: L10n.tr("form.title.copy")
        }
    }

    var isAdding: Bool {
        if case .add = purpose { return true }
        return false
    }

    /// Pull and push use the URL in the clone, so a changed URL has to be
    /// written there too.
    func updateClone(of configuration: RepositoryConfiguration) {
        Task {
            do {
                if dependencies.hasWorkingCopy(for: configuration.id) {
                    let directory = dependencies.workspace.workingCopyURL(for: configuration.id)
                    try await dependencies.gitEngine.setRemoteURL(configuration.remoteURL, at: directory)
                }
                dismiss()
            } catch {
                errorMessage = ErrorPresentation(error).message
            }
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

//
//  RepositoryListView.swift
//  gitmon
//

import SwiftUI
import GitKit

/// The list of configured repositories.
///
/// A split view: the repositories in the sidebar, the selected repository
/// with its own navigation stack in the detail column. On iPhone (compact
/// width) the split view collapses into a single navigation stack.
struct RepositoryListView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(RepositoryStore.self) private var store
    @State private var router = Router()
    @State private var selection: UUID?
    @State private var showsNewRepository = false
    @State private var showsSettings = false
    @State private var editedRepository: RepositoryConfiguration?
    @State private var copiedRepository: RepositoryConfiguration?
    @State private var repositoryToDelete: RepositoryConfiguration?
    @State private var errorMessage: String?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(store.repositories) { repository in
                    NavigationLink(value: repository.id) {
                        RepositoryRow(
                            repository: repository,
                            isCloned: dependencies.hasWorkingCopy(for: repository.id)
                        )
                    }
                    // iPad with pointer or long press: the same actions as the swipe.
                    .contextMenu {
                        Button {
                            editedRepository = repository
                        } label: {
                            Label(L10n.tr("common.edit"), systemImage: "pencil")
                        }
                        Button {
                            copiedRepository = repository
                        } label: {
                            Label(L10n.tr("repositories.copy"), systemImage: "plus.square.on.square")
                        }
                        Button(role: .destructive) {
                            repositoryToDelete = repository
                        } label: {
                            Label(L10n.tr("common.delete"), systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            repositoryToDelete = repository
                        } label: {
                            Label(L10n.tr("common.delete"), systemImage: "trash")
                        }
                        Button {
                            editedRepository = repository
                        } label: {
                            Label(L10n.tr("common.edit"), systemImage: "pencil")
                        }
                        .tint(.orange)
                    }
                }
            }
            .navigationTitle(L10n.tr("repositories.title"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showsSettings = true
                    } label: {
                        Label(L10n.tr("settings.title"), systemImage: "gear")
                    }
                    .keyboardShortcut(",")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsNewRepository = true
                    } label: {
                        Label(L10n.tr("repositories.add"), systemImage: "plus")
                    }
                    .keyboardShortcut("n")
                }
            }
        } detail: {
            NavigationStack(path: $router.path) {
                Group {
                    if let selection, let configuration = store.repository(with: selection) {
                        RepositoryView(session: dependencies.session(for: configuration))
                    } else {
                        ContentUnavailableView(
                            L10n.tr("repositories.select.title"),
                            systemImage: "sidebar.left",
                            description: Text(L10n.tr("repositories.select.message"))
                        )
                    }
                }
                .navigationDestination(for: Route.self) { route in
                    destination(for: route)
                }
            }
            // A fresh stack per repository, so no screens of the previous one linger.
            .id(selection)
        }
        .environment(router)
        // Another repository: start at its root.
        .onChange(of: selection) {
            router.path = []
        }
        // Leave the screens of a repository that was just deleted.
        .onChange(of: store.repositories.map(\.id)) { _, ids in
            let existing = Set(ids)
            if let selection, !existing.contains(selection) {
                self.selection = nil
            }
            if router.path.contains(where: { !existing.contains($0.repositoryID) }) {
                router.path = []
            }
        }
        .sheet(isPresented: $showsNewRepository) {
            NavigationStack { RepositoryFormView(configuration: nil) }
        }
        .sheet(item: $editedRepository) { repository in
            NavigationStack { RepositoryFormView(configuration: repository) }
        }
        .sheet(item: $copiedRepository) { repository in
            NavigationStack { RepositoryFormView(copying: repository) }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
        .confirmationDialog(
            L10n.tr("repositories.delete.title"),
            isPresented: Binding(get: { repositoryToDelete != nil }, set: { if !$0 { repositoryToDelete = nil } }),
            titleVisibility: .visible,
            presenting: repositoryToDelete
        ) { repository in
            Button(L10n.tr("common.delete"), role: .destructive) {
                do {
                    try dependencies.deleteRepository(repository.id)
                } catch {
                    errorMessage = ErrorPresentation(error).message
                }
            }
        } message: { repository in
            Text(L10n.tr("repositories.delete.message", repository.name))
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

    /// Resolves a route to its screen. All repository screens share the
    /// repository's session.
    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case let .repository(id):
            if let configuration = store.repository(with: id) {
                RepositoryView(session: dependencies.session(for: configuration))
            }
        case let .directory(id, path):
            if let configuration = store.repository(with: id) {
                DirectoryView(session: dependencies.session(for: configuration), path: path)
            }
        case let .file(id, path, mode):
            if let configuration = store.repository(with: id) {
                FileViewerView(session: dependencies.session(for: configuration), path: path, initialMode: mode)
            }
        case let .log(id):
            if let configuration = store.repository(with: id) {
                LogView(session: dependencies.session(for: configuration))
            }
        case let .commit(id, commit):
            if let configuration = store.repository(with: id) {
                CommitDetailView(session: dependencies.session(for: configuration), commit: commit)
            }
        }
    }
}

/// One row of the repository list.
private struct RepositoryRow: View {
    let repository: RepositoryConfiguration
    let isCloned: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: repository.transport == .ssh ? "lock.shield" : "globe")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(repository.name)
                    .font(.headline)
                Text(repository.remoteURL)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !isCloned {
                    Text(L10n.tr("repositories.notCloned"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    let dependencies = PreviewData.dependencies()
    let _ = PreviewData.session(in: dependencies) // writes the sample working copy
    RepositoryListView()
        .previewEnvironment(dependencies)
}

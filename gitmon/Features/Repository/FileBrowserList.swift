//
//  FileBrowserList.swift
//  gitmon
//

import SwiftUI
import GitKit
import UniformTypeIdentifiers

/// Lists the contents of one directory of the working copy.
///
/// * Tap a folder to open it, tap a file to view it (markdown can be
///   switched between raw text and preview in the viewer).
/// * Long press a file for "Edit as text", "Edit as hex" and "Stage".
/// * Changed files carry a status marker such as **U** (updated).
/// * The **+** menu creates a file or folder, or imports files from the
///   Files app into this directory.
struct FileBrowserList: View {
    let session: RepositorySession
    /// Shows the repository information above the files (root only).
    let showsHeader: Bool

    @State private var model: FileBrowserModel
    @State private var editRequest: EditRequest?
    @State private var newItemKind: FileBrowserModel.NewItemKind?
    @State private var newItemName = ""
    @State private var showsImporter = false

    /// - Parameter path: Directory relative to the working copy root ("" for
    ///   the root).
    init(session: RepositorySession, path: String, showsHeader: Bool = false) {
        self.session = session
        self.showsHeader = showsHeader
        _model = State(initialValue: FileBrowserModel(session: session, path: path))
    }

    var body: some View {
        List {
            if showsHeader {
                RepositoryInfoSection(session: session)
            }
            Section {
                if model.entries.isEmpty {
                    Text(L10n.tr("files.empty"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.entries) { entry in
                        row(for: entry)
                    }
                }
            } header: {
                Text(L10n.tr("repository.files"))
            } footer: {
                if !session.statuses.isEmpty {
                    Text(L10n.tr("files.legend"))
                }
            }
        }
        .refreshable { await session.refresh() }
        .task(id: session.contentVersion) { model.reload() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        newItemName = ""
                        newItemKind = .file
                    } label: {
                        Label(L10n.tr("add.newFile"), systemImage: "doc.badge.plus")
                    }
                    Button {
                        newItemName = ""
                        newItemKind = .folder
                    } label: {
                        Label(L10n.tr("add.newFolder"), systemImage: "folder.badge.plus")
                    }
                    Button {
                        showsImporter = true
                    } label: {
                        Label(L10n.tr("add.import"), systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Label(L10n.tr("add.title"), systemImage: "plus")
                }
                .disabled(session.isBusy)
            }
        }
        .alert(
            L10n.tr(newItemKind == .folder ? "add.newFolder" : "add.newFile"),
            isPresented: Binding(get: { newItemKind != nil }, set: { if !$0 { newItemKind = nil } })
        ) {
            TextField(L10n.tr("add.name"), text: $newItemName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(L10n.tr("add.create")) { createNewItem() }
            Button(L10n.tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.tr(newItemKind == .folder ? "add.folder.message" : "add.file.message"))
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            model.importItems(result)
        }
        .alert(
            L10n.tr("error.title"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .sheet(item: $editRequest) { request in
            FileEditorView(session: session, path: request.path, mode: request.mode)
        }
    }

    // MARK: - Adding files

    private func createNewItem() {
        guard let kind = newItemKind else { return }
        if let path = model.createItem(kind, named: newItemName) {
            // Start writing right away.
            editRequest = EditRequest(path: path, mode: .text)
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func row(for entry: FileEntry) -> some View {
        if entry.isDirectory {
            NavigationLink(value: Route.directory(repositoryID: session.repositoryID, path: entry.relativePath)) {
                FileRowLabel(
                    entry: entry, status: nil, containsChanges: session.directoryContainsChanges(entry.relativePath)
                )
            }
        } else {
            fileRow(for: entry)
                .contextMenu { contextMenu(for: entry) }
        }
    }

    private func fileRow(for entry: FileEntry) -> some View {
        NavigationLink(value: Route.file(repositoryID: session.repositoryID, path: entry.relativePath, mode: .automatic)) {
            FileRowLabel(entry: entry, status: session.status(forPath: entry.relativePath), containsChanges: false)
        }
    }

    @ViewBuilder
    private func contextMenu(for entry: FileEntry) -> some View {
        Button {
            editRequest = EditRequest(path: entry.relativePath, mode: .text)
        } label: {
            Label(L10n.tr("edit.asText"), systemImage: "character.cursor.ibeam")
        }
        Button {
            editRequest = EditRequest(path: entry.relativePath, mode: .hex)
        } label: {
            Label(L10n.tr("edit.asHex"), systemImage: "number.square")
        }
        if session.status(forPath: entry.relativePath)?.hasUnstagedChanges == true {
            Divider()
            Button {
                Task { await session.stage([entry.relativePath]) }
            } label: {
                Label(L10n.tr("action.stage"), systemImage: "plus.circle")
            }
        }
    }
}

/// A request to open the editor for a file.
struct EditRequest: Identifiable {
    let path: String
    let mode: FileEditorModel.Mode
    var id: String { "\(path)#\(mode)" }
}

/// Icon, name, status marker and size of a file or folder.
struct FileRowLabel: View {
    let entry: FileEntry
    let status: GitFileStatus?
    let containsChanges: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(entry.isDirectory ? Color.accentColor : .secondary)
                .frame(width: 22)
            Text(entry.name)
                .lineLimit(1)
                .truncationMode(.middle)
            if let status {
                StatusBadge(status: status)
            } else if containsChanges {
                Circle()
                    .fill(.orange)
                    .frame(width: 7, height: 7)
                    .accessibilityLabel(L10n.tr("status.folderChanged"))
            }
            Spacer(minLength: 8)
            if let size = entry.size {
                Text(size.localizedByteCount)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var icon: String {
        if entry.isDirectory { return "folder.fill" }
        switch (entry.name as NSString).pathExtension.lowercased() {
        case "md", "markdown", "txt", "rtf": return "doc.text"
        case "swift", "c", "h", "m", "js", "ts", "py", "rb", "go", "rs", "java", "kt", "sh", "json", "yml", "yaml", "xml", "html", "css":
            return "chevron.left.forwardslash.chevron.right"
        case "png", "jpg", "jpeg", "gif", "heic", "heif", "svg", "webp", "bmp", "tif", "tiff", "ico": return "photo"
        case "pdf": return "doc.richtext"
        case "zip", "gz", "tar", "7z": return "doc.zipper"
        default: return "doc"
        }
    }
}

/// Git status marker, for example **U** for an updated (modified) file.
///
/// Orange markers are not yet staged, green markers are staged for commit.
struct StatusBadge: View {
    let status: GitFileStatus

    var body: some View {
        Text(letter)
            .font(.caption.weight(.bold).monospaced())
            .foregroundStyle(color)
            .accessibilityLabel(accessibilityText)
    }

    private var change: GitChange? { status.effectiveChange }

    private var letter: String { change?.marker ?? "" }

    private var color: Color {
        if change == .conflicted { return .red }
        return status.hasUnstagedChanges ? .orange : .green
    }

    private var accessibilityText: String {
        change?.title ?? L10n.tr("status.unchanged")
    }
}

extension GitChange {
    /// One letter marker shown behind a file name, e.g. **U** for updated.
    var marker: String {
        switch self {
        case .modified, .typeChanged: "U"
        case .untracked: "N"
        case .added: "A"
        case .deleted: "D"
        case .renamed: "R"
        case .conflicted: "C"
        }
    }

    /// Localized name, also used as accessibility label of the marker.
    var title: String {
        switch self {
        case .modified, .typeChanged: L10n.tr("status.updated")
        case .untracked: L10n.tr("status.new")
        case .added: L10n.tr("status.added")
        case .deleted: L10n.tr("status.deleted")
        case .renamed: L10n.tr("status.renamed")
        case .conflicted: L10n.tr("status.conflicted")
        }
    }
}

#Preview {
    NavigationStack {
        FileBrowserList(session: PreviewData.session(), path: "", showsHeader: true)
    }
}

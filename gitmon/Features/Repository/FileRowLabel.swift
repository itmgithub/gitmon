//
//  FileRowLabel.swift
//  gitmon
//

import SwiftUI
import GitKit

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

#Preview {
    List {
        FileRowLabel(
            entry: FileEntry(name: "README.md", relativePath: "README.md", isDirectory: false, size: 1234),
            status: PreviewGitEngine.statuses.first, containsChanges: false
        )
    }
}

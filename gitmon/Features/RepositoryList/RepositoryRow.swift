//
//  RepositoryRow.swift
//  gitmon
//

import SwiftUI
import GitKit

/// One row of the repository list.
struct RepositoryRow: View {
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
    List { RepositoryRow(repository: PreviewData.repository, isCloned: false) }
}

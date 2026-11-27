//
//  HexView.swift
//  gitmon
//

import SwiftUI
import ContentKit

/// Classic hex dump (offset, hex bytes, ASCII) for binary files.
///
/// Rows are produced lazily, so even large files open instantly.
struct HexView: View {
    let data: Data
    /// Fixed row length; nil chooses one that fits the width.
    var bytesPerRow: Int?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let bytesPerRow = bytesPerRow ?? (sizeClass == .regular ? 16 : HexFormatter.defaultBytesPerRow)
        let rowCount = HexFormatter.rowCount(forByteCount: data.count, bytesPerRow: bytesPerRow)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("viewer.binary", data.count.localizedByteCount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
                ForEach(0..<rowCount, id: \.self) { index in
                    let row = HexFormatter.row(index, of: data, bytesPerRow: bytesPerRow)
                    HStack(spacing: 12) {
                        Text(row.offsetText).foregroundStyle(.secondary)
                        Text(row.hexText)
                        Text(row.asciiText).foregroundStyle(.secondary)
                    }
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()
                    .textSelection(.enabled)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    HexView(data: Data((0...200).map { UInt8($0) }))
}

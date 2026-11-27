//
//  MarkdownPreview.swift
//  gitmon
//

import SwiftUI
import ContentKit

/// Renders a ``MarkdownDocument`` with native SwiftUI views.
struct MarkdownPreview: View {
    let document: MarkdownDocument

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(document.blocks) { block in
                    MarkdownBlockView(block: block)
                        .padding(.leading, CGFloat(block.quoteDepth) * 14)
                        .overlay(alignment: .leading) {
                            if block.quoteDepth > 0 {
                                Rectangle()
                                    .fill(.quaternary)
                                    .frame(width: 3)
                            }
                        }
                }
            }
            .padding()
            // Long lines are hard to read on an iPad; center a readable column.
            .frame(maxWidth: 800, alignment: .leading)
            .frame(maxWidth: .infinity)
            .textSelection(.enabled)
        }
    }
}

/// One block: heading, paragraph, list item, code, table or rule.
private struct MarkdownBlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block.kind {
        case .paragraph:
            Text(block.content)
                .foregroundStyle(block.quoteDepth > 0 ? .secondary : .primary)

        case let .heading(level):
            VStack(alignment: .leading, spacing: 4) {
                Text(block.content)
                    .font(Self.font(forHeading: level))
                    .padding(.top, level <= 2 ? 8 : 4)
                if level <= 2 { Divider() }
            }

        case let .listItem(marker, depth):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Group {
                    switch marker {
                    case .bullet: Text(depth > 1 ? "◦" : "•")
                    case let .number(number): Text("\(number).").monospacedDigit()
                    case nil: Text(" ")
                    }
                }
                .frame(minWidth: 18, alignment: .trailing)
                Text(block.content)
            }
            .padding(.leading, CGFloat(depth - 1) * 18)

        case .codeBlock:
            ScrollView(.horizontal) {
                Text(block.content)
                    .font(.system(.footnote, design: .monospaced))
                    .padding(10)
            }
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))

        case .thematicBreak:
            Divider().padding(.vertical, 4)

        case let .table(rows, headerRowCount):
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                Text(cell).fontWeight(index < headerRowCount ? .semibold : .regular)
                            }
                        }
                        if index == headerRowCount - 1 { Divider() }
                    }
                }
                .padding(10)
            }
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private static func font(forHeading level: Int) -> Font {
        switch level {
        case 1: .largeTitle.bold()
        case 2: .title.bold()
        case 3: .title2.bold()
        case 4: .title3.bold()
        default: .headline
        }
    }
}

#Preview {
    MarkdownPreview(document: MarkdownDocument(parsing: """
    # GITmon
    *GIT - In the Middle of Nowhere*

    - clone
    - commit
      - met bericht

    ```swift
    print("hello")
    ```

    > Quote

    | A | B |
    |---|---|
    | 1 | 2 |
    """))
}

//
//  MarkdownDocument.swift
//  ContentKit
//

import Foundation

/// A markdown document split into renderable blocks.
///
/// Foundation's markdown parser produces one `AttributedString` in which block
/// structure (headings, lists, code blocks, tables…) is only described by
/// `PresentationIntent` attributes. SwiftUI's `Text` renders inline styling
/// (emphasis, code, links) but ignores block structure, so this type turns
/// the presentation intents into a flat list of blocks that a view can lay out.
public struct MarkdownDocument: Sendable, Equatable {

    public let blocks: [MarkdownBlock]

    public init(blocks: [MarkdownBlock]) {
        self.blocks = blocks
    }

    /// Parses `markdown` (CommonMark + GitHub flavoured extensions).
    public init(parsing markdown: String) {
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .full,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        guard let attributed = try? AttributedString(markdown: markdown, options: options) else {
            self.blocks = [MarkdownBlock(id: 0, kind: .paragraph, content: AttributedString(markdown))]
            return
        }
        var builder = Builder()
        for (intent, range) in attributed.runs[\.presentationIntent] {
            builder.add(AttributedString(attributed[range]), intent: intent)
        }
        self.blocks = builder.finish()
    }
}

/// A single block of a ``MarkdownDocument``.
public struct MarkdownBlock: Sendable, Equatable, Identifiable {

    /// Marker in front of a list item.
    public enum ListMarker: Sendable, Equatable {
        case bullet
        case number(Int)
    }

    public enum Kind: Sendable, Equatable {
        case paragraph
        case heading(level: Int)
        case codeBlock(language: String?)
        /// A list item; `marker` is nil for follow-up paragraphs of the same item.
        case listItem(marker: ListMarker?, depth: Int)
        case thematicBreak
        /// A table; the first `headerRowCount` rows are header rows.
        case table(rows: [[AttributedString]], headerRowCount: Int)
    }

    public let id: Int
    public let kind: Kind
    /// Inline formatted text of the block (empty for tables and breaks).
    public let content: AttributedString
    /// Nesting level of block quotes around this block (0 = not quoted).
    public let quoteDepth: Int

    public init(id: Int, kind: Kind, content: AttributedString, quoteDepth: Int = 0) {
        self.id = id
        self.kind = kind
        self.content = content
        self.quoteDepth = quoteDepth
    }
}

// MARK: - Builder

extension MarkdownDocument {

    /// Accumulates blocks while iterating over presentation intent runs.
    private struct Builder {
        private var blocks: [MarkdownBlock] = []
        private var seenListItems: Set<Int> = []
        private var table: PendingTable?

        /// A table that is being collected cell by cell.
        private struct PendingTable {
            let identity: Int
            let quoteDepth: Int
            /// Row key → (column → content). Header rows use negative keys.
            var cells: [Int: [Int: AttributedString]] = [:]
            var headerRows: Set<Int> = []
        }

        mutating func add(_ content: AttributedString, intent: PresentationIntent?) {
            guard let intent else {
                flushTable()
                append(.paragraph, content)
                return
            }
            let components = intent.components
            let quoteDepth = components.filter { $0.kind == .blockQuote }.count

            if let tableComponent = components.first(where: { if case .table = $0.kind { true } else { false } }) {
                addTableCell(content, components: components, tableIdentity: tableComponent.identity, quoteDepth: quoteDepth)
                return
            }
            flushTable()

            for component in components {
                switch component.kind {
                case let .codeBlock(language):
                    var code = String(content.characters)
                    if code.hasSuffix("\n") { code.removeLast() }
                    append(.codeBlock(language: language), AttributedString(code), quoteDepth: quoteDepth)
                    return
                case let .header(level):
                    append(.heading(level: level), content, quoteDepth: quoteDepth)
                    return
                case .thematicBreak:
                    append(.thematicBreak, AttributedString(), quoteDepth: quoteDepth)
                    return
                case let .listItem(ordinal):
                    let depth = components.filter { $0.kind == .orderedList || $0.kind == .unorderedList }.count
                    let isFirstParagraph = seenListItems.insert(component.identity).inserted
                    var marker: MarkdownBlock.ListMarker?
                    if isFirstParagraph {
                        let isOrdered = Self.parentListIsOrdered(of: component, in: components)
                        marker = isOrdered ? .number(ordinal) : .bullet
                    }
                    append(.listItem(marker: marker, depth: depth), content, quoteDepth: quoteDepth)
                    return
                default:
                    continue
                }
            }
            append(.paragraph, content, quoteDepth: quoteDepth)
        }

        mutating func finish() -> [MarkdownBlock] {
            flushTable()
            return blocks
        }

        // MARK: Helpers

        private mutating func append(_ kind: MarkdownBlock.Kind, _ content: AttributedString, quoteDepth: Int = 0) {
            blocks.append(MarkdownBlock(id: blocks.count, kind: kind, content: content, quoteDepth: quoteDepth))
        }

        /// The list directly containing `item` (components are innermost first).
        private static func parentListIsOrdered(
            of item: PresentationIntent.IntentType, in components: [PresentationIntent.IntentType]
        ) -> Bool {
            guard let index = components.firstIndex(of: item) else { return false }
            return components[(index + 1)...].first { $0.kind == .orderedList || $0.kind == .unorderedList }?.kind == .orderedList
        }

        private mutating func addTableCell(
            _ content: AttributedString, components: [PresentationIntent.IntentType],
            tableIdentity: Int, quoteDepth: Int
        ) {
            if table?.identity != tableIdentity {
                flushTable()
                table = PendingTable(identity: tableIdentity, quoteDepth: quoteDepth)
            }
            var row = 0
            var column = 0
            var isHeader = false
            for component in components {
                switch component.kind {
                case let .tableCell(columnIndex): column = columnIndex
                case let .tableRow(rowIndex): row = rowIndex
                case .tableHeaderRow: isHeader = true
                default: break
                }
            }
            let key = isHeader ? -1 : row
            if isHeader { table?.headerRows.insert(key) }
            table?.cells[key, default: [:]][column, default: AttributedString()].append(content)
        }

        private mutating func flushTable() {
            guard let pending = table else { return }
            table = nil
            let columnCount = (pending.cells.values.compactMap { $0.keys.max() }.max() ?? -1) + 1
            let rows = pending.cells.keys.sorted().map { key in
                (0..<columnCount).map { pending.cells[key]?[$0] ?? AttributedString() }
            }
            append(.table(rows: rows, headerRowCount: pending.headerRows.count), AttributedString(), quoteDepth: pending.quoteDepth)
        }
    }
}

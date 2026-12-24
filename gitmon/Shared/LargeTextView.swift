//
//  LargeTextView.swift
//  gitmon
//
//  A UITextView wrapper that stays fast for texts of many megabytes.
//
//  SwiftUI's `TextEditor` binds the text to a `String` state, which copies
//  and diffs the complete text on every keystroke – unusable for large
//  files. Here UIKit owns the text; the controller only records *that* it
//  changed and reads the text once, when saving. TextKit 1 with
//  non-contiguous layout only lays out the visible part of the document.
//

import SwiftUI
import UIKit
import Observation
import ContentKit

/// Gives access to the text of a ``LargeTextView`` without copying it on
/// every change.
@Observable
final class LargeTextController {
    /// `true` once the user changed the text.
    fileprivate(set) var hasChanges = false

    @ObservationIgnored fileprivate weak var textView: UITextView?

    /// The current text (reads the text view; call when saving).
    var text: String { textView?.text ?? "" }
}

struct LargeTextView: UIViewRepresentable {

    enum Keyboard {
        /// Regular text and code: no autocorrection, no smart punctuation.
        case text
        /// Hexadecimal input: ASCII keyboard with capitals.
        case hex
    }

    let initialText: String
    var isEditable = true
    var keyboard: Keyboard = .text
    var controller: LargeTextController?
    /// Parts of the text with their own color. May change later on.
    var highlights: [SyntaxToken] = []

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView(usingTextLayoutManager: false)
        textView.layoutManager.allowsNonContiguousLayout = true
        let size = UIFont.preferredFont(forTextStyle: .footnote).pointSize
        textView.font = UIFontMetrics(forTextStyle: .footnote)
            .scaledFont(for: .monospacedSystemFont(ofSize: size, weight: .regular))
        textView.adjustsFontForContentSizeCategory = true
        textView.isEditable = isEditable
        textView.isSelectable = true
        textView.alwaysBounceVertical = true
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        textView.backgroundColor = .clear

        // Code and hex must be typed literally.
        textView.autocorrectionType = .no
        textView.spellCheckingType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.autocapitalizationType = keyboard == .hex ? .allCharacters : .none
        textView.keyboardType = keyboard == .hex ? .asciiCapable : .default

        textView.text = initialText
        textView.delegate = context.coordinator
        controller?.textView = textView
        context.coordinator.show(highlights, in: textView)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        // The text is owned by UIKit; only the colors come from SwiftUI.
        context.coordinator.show(highlights, in: textView)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        private let controller: LargeTextController?
        private var shownHighlights: [SyntaxToken] = []

        init(controller: LargeTextController?) {
            self.controller = controller
        }

        /// Colors the text, only when something changed. The scroll position
        /// and the selection stay as they are.
        func show(_ highlights: [SyntaxToken], in textView: UITextView) {
            guard highlights != shownHighlights else { return }
            shownHighlights = highlights
            SyntaxHighlighting.apply(highlights, to: textView.textStorage)
        }

        func textViewDidChange(_ textView: UITextView) {
            if controller?.hasChanges == false { controller?.hasChanges = true }
        }
    }
}

#Preview {
    LargeTextView(initialText: (1...200).map { "Line \($0)" }.joined(separator: "\n"))
}

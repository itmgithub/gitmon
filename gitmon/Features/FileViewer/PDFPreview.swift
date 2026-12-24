//
//  PDFPreview.swift
//  gitmon
//

import SwiftUI
import PDFKit

struct PDFPreview: View {
    let data: Data
    @State private var document: PDFDocument?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            if let document {
                PDFKitView(document: document)
                MediaInfoBar(text: [
                    "PDF",
                    L10n.tr("preview.pages", document.pageCount),
                    data.count.localizedByteCount,
                ].joined(separator: " · "))
            } else if failed {
                ContentUnavailableView(
                    L10n.tr("preview.unreadable"),
                    systemImage: "doc.badge.ellipsis",
                    description: Text(L10n.tr("preview.unreadable.message", "PDF"))
                )
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .task(id: data) {
            document = PDFDocument(data: data)
            failed = document == nil
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = document
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

#Preview {
    // Not a PDF, so this shows the "unreadable" state.
    PDFPreview(data: Data())
}

//
//  DirectoryView.swift
//  gitmon
//

import SwiftUI

/// A sub directory of the working copy.
struct DirectoryView: View {
    let session: RepositorySession
    let path: String
    @State private var showsCommit = false

    var body: some View {
        FileBrowserList(session: session, path: path)
            .navigationTitle((path as NSString).lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                GitActionsToolbar(session: session, showsCommit: $showsCommit)
            }
            .sheet(isPresented: $showsCommit) {
                CommitView(session: session)
            }
            .repositorySessionFeedback(session)
    }
}

#Preview {
    NavigationStack {
        DirectoryView(session: PreviewData.session(), path: "Sources")
    }
}

//
//  Router.swift
//  gitmon
//

import Foundation
import Observation
import GitKit

/// How a file is presented in the viewer.
enum FileViewMode: Hashable {
    /// Text as text, binary as hex.
    case automatic
    /// Markdown shown as source text.
    case raw
    /// Markdown rendered.
    case preview
}

/// Destinations of the main navigation stack.
enum Route: Hashable {
    case repository(UUID)
    case directory(repositoryID: UUID, path: String)
    case file(repositoryID: UUID, path: String, mode: FileViewMode)
    case log(repositoryID: UUID)
    case branches(repositoryID: UUID)
    case commit(repositoryID: UUID, commit: GitCommitInfo)
}

extension Route {
    /// The repository a route belongs to.
    var repositoryID: UUID {
        switch self {
        case let .repository(id): id
        case let .directory(id, _), let .file(id, _, _), let .log(id), let .branches(id), let .commit(id, _): id
        }
    }
}

/// Owns the navigation path, so the app can navigate programmatically
/// (for example back to the list after a repository was deleted).
@Observable
final class Router {
    var path: [Route] = []

    func push(_ route: Route) {
        path.append(route)
    }
}

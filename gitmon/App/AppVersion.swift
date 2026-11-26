//
//  AppVersion.swift
//  gitmon
//

import Foundation

/// Version information shown in the app, formatted as `v0.9 (abcde)`.
///
/// * The version is the marketing version (`MARKETING_VERSION`).
/// * The build is the first 5 characters of the git commit the app was built
///   from. A build phase ("Stamp Git Commit") writes it into Info.plist under
///   the `GitCommitHash` key.
enum AppVersion {

    static var marketingVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"
    }

    static var commitHash: String {
        Bundle.main.object(forInfoDictionaryKey: "GitCommitHash") as? String ?? "00000"
    }

    /// For example `v0.9 (abcde)`.
    static var displayString: String {
        "v\(marketingVersion) (\(commitHash))"
    }
}

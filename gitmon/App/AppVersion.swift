//
//  AppVersion.swift
//  gitmon
//

import Foundation

/// Version information shown in the app, formatted as `vX.Y (YYYYMMDD##)`.
///
/// * The version is the marketing version (`MARKETING_VERSION`).
/// * The build is the build number (`CURRENT_PROJECT_VERSION`): the build
///   date followed by a two digit increment, for example `2026121301`.
enum AppVersion {

    static var marketingVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    /// For example `v1.0 (2026121301)`.
    static var displayString: String {
        "v\(marketingVersion) (\(buildNumber))"
    }
}

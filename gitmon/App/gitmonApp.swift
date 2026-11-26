//
//  gitmonApp.swift
//  gitmon
//
//  Created by Mark Feenstra on 20/11/2026.
//

import SwiftUI

/// Entry point of GITmon.
@main
struct GitmonApp: App {

    @State private var dependencies = AppDependencies.live()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(dependencies)
                .environment(dependencies.repositoryStore)
                .environment(dependencies.localization)
                // Dates, numbers and system controls follow the in-app language.
                .environment(\.locale, dependencies.localization.locale)
        }
    }
}

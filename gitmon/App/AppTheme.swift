//
//  AppTheme.swift
//  gitmon
//

import SwiftUI
import UIKit

/// Appearance chosen in the settings; follows the system by default.
enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark

    /// `UserDefaults` key of the choice.
    static let defaultsKey = "selectedTheme"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: L10n.tr("settings.theme.system")
        case .light: L10n.tr("settings.theme.light")
        case .dark: L10n.tr("settings.theme.dark")
        }
    }

    fileprivate var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Applies the theme to the window this view is in.
///
/// `preferredColorScheme` does not reach sheets that are already open, such
/// as the settings themselves, when it changes back to the system theme.
struct ThemeApplier: UIViewRepresentable {
    let theme: AppTheme

    func makeUIView(context: Context) -> WindowStyleView { WindowStyleView() }

    func updateUIView(_ view: WindowStyleView, context: Context) {
        view.style = theme.interfaceStyle
    }

    final class WindowStyleView: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { window?.overrideUserInterfaceStyle = style }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = style
        }
    }
}

//
//  LocalizedFormatting.swift
//  gitmon
//
//  Formatting that follows the language chosen in the app's settings instead
//  of the system language (which `formatted()` uses by default).
//

import Foundation

extension Date {
    /// Date and time in the app language, e.g. "7 mrt 2012 om 00:06:50".
    func localized(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        formatted(Date.FormatStyle(date: date, time: time, locale: L10n.locale))
    }
}

extension Int {
    /// File size in the app language, e.g. "1,2 MB"; "empty" for 0 bytes
    /// (the system would show "0 kB" or "Zero KB").
    var localizedByteCount: String {
        self == 0 ? L10n.tr("size.empty") : formatted(.byteCount(style: .file).locale(L10n.locale))
    }
}

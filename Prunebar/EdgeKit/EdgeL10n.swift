import Foundation

/// String lookup for EdgeKit. Keys are prefixed `edge.` and live in the host app's Localizable.strings.
enum EdgeL10n {
    /// Bundle that holds the app's Localizable.strings (tests and previews may swap it).
    nonisolated(unsafe) static var bundle: Bundle = .main

    static func t(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale.current, arguments: args)
    }
}

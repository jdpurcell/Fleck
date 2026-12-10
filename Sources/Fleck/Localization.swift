import Foundation

enum Language: String, CaseIterable {
    case system, en, es, de, fr, ru
    case zhHans = "zh-Hans"
    case ja, ko

    var resolved: Language {
        self == .system ? Self.preferred(for: Locale.preferredLanguages) : self
    }

    static func preferred(for preferences: [String]) -> Language {
        let supported = allCases.filter { $0 != .system }.map(\.rawValue)
        let match = Bundle.preferredLocalizations(from: supported, forPreferences: preferences).first ?? "en"
        return Language(rawValue: match) ?? .en
    }

    var displayName: String {
        guard self != .system else { return localized("System") }
        let locale = Locale(identifier: rawValue)
        return (locale.localizedString(forIdentifier: rawValue) ?? rawValue).capitalized(with: locale)
    }
}

enum Localization {
    nonisolated(unsafe) static var language = Language.system
    static let resources = Bundle.module
    private static let bundles: [String: Bundle] = Dictionary(uniqueKeysWithValues:
        resources.localizations.compactMap { language in
            guard let url = resources.url(forResource: language, withExtension: "lproj"),
                  let bundle = Bundle(url: url) else { return nil }
            return (language, bundle)
        })

    static let english = bundles["en"] ?? resources
    static var bundle: Bundle { bundles[language.resolved.rawValue] ?? english }
}

func localized(_ key: String, _ arguments: CVarArg..., table: String? = nil) -> String {
    var language = Localization.language.resolved
    var text = Localization.bundle.localizedString(forKey: key, value: key, table: table)
    if text == key {
        // English plural resources must also be available when a translation
        // is missing, rather than formatting the raw plural key directly.
        text = Localization.english.localizedString(forKey: key, value: key, table: table)
        language = .en
    }
    guard !arguments.isEmpty else { return text }
    return String(format: text, locale: Locale(identifier: language.rawValue), arguments: arguments)
}

import Foundation

/// The languages of the app. Texts live in Resources/Localizable.xcstrings and guides in one file per language.
nonisolated enum AppLanguage: String, Codable, CaseIterable, Sendable, Identifiable {
    case english = "en", spanish = "es"
    var id: String { rawValue }
    /// Always in its own language, so that anyone can find theirs.
    var name: String { self == .english ? "English" : "Español" }
    var other: AppLanguage { self == .english ? .spanish : .english }

    /// The iPhone's language if the app speaks it; otherwise, English.
    static var ofThePhone: AppLanguage { Locale.preferredLanguages.lazy.compactMap { AppLanguage(rawValue: String($0.prefix(2))) }.first ?? .english }
}

/// Where the user plays. It decides which buttons are drawn and whether goals are called trophies or achievements.
nonisolated enum Console: String, Codable, CaseIterable, Sendable, Identifiable {
    case playstation, xbox
    var id: String { rawValue }
    var name: String { self == .playstation ? "PlayStation" : "Xbox" }
    var symbol: String { self == .playstation ? "playstation.logo" : "xbox.logo" }
}

/// What the texts depend on. It can be read from any thread, because search and plans work off the main one.
nonisolated enum AppContext {
    private struct Values { var language: AppLanguage; var console: Console; var bundle: Bundle }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var values = Values(language: .ofThePhone, console: .playstation, bundle: folder(.ofThePhone))

    private static func folder(_ l: AppLanguage) -> Bundle { Bundle.main.path(forResource: l.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main }
    private static func read<T>(_ f: (Values) -> T) -> T { lock.lock(); defer { lock.unlock() }; return f(values) }

    static var language: AppLanguage { read(\.language) }
    static var console: Console { read(\.console) }
    static var bundle: Bundle { read(\.bundle) }
    static var locale: Locale { Locale(identifier: language.rawValue) }

    static func use(_ language: AppLanguage?, _ console: Console) {
        let l = language ?? .ofThePhone, b = folder(l)
        lock.lock()
        defer { lock.unlock() }
        values = Values(language: l, console: console, bundle: b)
    }
}

/// A text with gaps. Every gap is stored as %@, whatever its type, so the key never depends on what goes inside.
nonisolated struct LocalizedText: ExpressibleByStringInterpolation {
    var key: String
    var arguments: [String]

    struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var arguments: [String] = []
        init(literalCapacity: Int, interpolationCount: Int) {}
        mutating func appendLiteral(_ s: String) { key += s.replacingOccurrences(of: "%", with: "%%") }
        mutating func appendInterpolation<T>(_ v: T) { key += "%@"; arguments.append(String(describing: v)) }
        mutating func appendInterpolation<F: FormatStyle>(_ v: F.FormatInput, format: F) where F.FormatOutput == String { key += "%@"; arguments.append(format.format(v)) }
    }

    /// Puts the arguments in a translated pattern. It understands %@, %2$@ and %%.
    func filled(_ pattern: String) -> String {
        var r = "", next = 0, i = pattern.startIndex
        while i < pattern.endIndex {
            guard pattern[i] == "%" else { r.append(pattern[i]); i = pattern.index(after: i); continue }
            let rest = pattern[i...].dropFirst()
            if rest.first == "%" { r += "%"; i = pattern.index(i, offsetBy: 2); continue }
            let digits = rest.prefix { $0.isNumber }, tail = rest.dropFirst(digits.count)
            let n = digits.isEmpty ? next : (Int(digits) ?? 1) - 1, mark = digits.isEmpty ? "@" : "$@"
            guard tail.hasPrefix(mark), arguments.indices.contains(n) else { r += "%"; i = pattern.index(after: i); continue }
            if digits.isEmpty { next += 1 }
            r += arguments[n]
            i = pattern.index(i, offsetBy: 1 + digits.count + mark.count)
        }
        return r
    }

    init(stringLiteral s: String) { key = s.replacingOccurrences(of: "%", with: "%%"); arguments = [] }
    init(stringInterpolation i: StringInterpolation) { key = i.key; arguments = i.arguments }
}

/// The text in the chosen language. The English one is the key, so a missing translation shows in English.
nonisolated func loc(_ t: LocalizedText) -> String {
    Wording.forConsole(t.filled(AppContext.bundle.localizedString(forKey: t.key, value: t.key, table: nil)))
}

/// For texts that are not written where they are shown, such as the names of an enum's cases.
nonisolated func loc(dynamic s: String) -> String { loc(LocalizedText(stringLiteral: s)) }

extension RawRepresentable where RawValue == String {
    /// The raw value is the English text.
    nonisolated var shown: String { loc(dynamic: rawValue) }
}

/// On Xbox there are achievements instead of trophies, and no platinum.
nonisolated enum Wording {
    private static let english = [("Trophies", "Achievements"), ("trophies", "achievements"), ("A trophy", "An achievement"), (" a trophy", " an achievement"), ("Trophy", "Achievement"), ("trophy", "achievement"), ("my platinum", "my achievements"), ("the platinum", "the achievements"), ("The platinum", "The achievements"), ("Platinum", "All achievements"), ("platinum", "all achievements")]
    private static let spanish = [("Trofeos", "Logros"), ("trofeos", "logros"), ("Trofeo", "Logro"), ("trofeo", "logro"), ("mi platino", "mis logros"), ("del platino", "de los logros"), ("al platino", "a los logros"), ("el platino", "los logros"), ("El platino", "Los logros"), ("Platino", "Todos los logros"), ("platino", "todos los logros")]

    static func forConsole(_ s: String) -> String {
        guard AppContext.console == .xbox else { return s }
        return (AppContext.language == .english ? english : spanish).reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Advice about the other console's menus is noise.
    static func applies(_ s: String) -> Bool { AppContext.console == .playstation || !["PS5", "PlayStation", "{touchpad} >", "{options}"].contains { s.contains($0) } }
}

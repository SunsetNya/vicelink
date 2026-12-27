import SwiftUI

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// The colors come from the icon: the turquoise sky, the feathers, the gold of the glasses and the ink of the beak.
enum Palette {
    static let backdrop = Color(hex: "08131F")
    static let panel = Color(hex: "102131")
    static let line = Color.white.opacity(0.1)
    static let coral = Color(hex: "FF6F75")
    static let turquoise = Color(hex: "4CC7C4")
    static let gold = Color(hex: "F3BE62")
    static let arena = Color(hex: "FBEBD0")
    static let lilac = Color(hex: "B7A3F0")
    /// The way to your destination, in the color the game uses for it.
    static let route = Color(hex: "35E0CB")
    /// The green of the road signs.
    static let sign = Color(hex: "0B6B4E")
    static let muted = Color(hex: "A9BCCB")
}

extension Glass {
    /// Over the day map, regular glass turns pale and white text disappears: here it is always tinted.
    static let map = Glass.regular.tint(Color(hex: "0B1826").opacity(0.68))
}

extension Font {
    /// Wide type, like the signs of the coastal motels. For titles and numbers.
    static func label(_ t: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: t, weight: weight).width(.expanded) }
    static let title = Font.system(.title2, weight: .heavy).width(.expanded)
    static let blockTitle = Font.system(.headline, weight: .bold).width(.expanded)
    static let datum = Font.system(.subheadline, weight: .semibold).monospacedDigit()
}

extension Metal {
    var colors: [Color] {
        switch self {
        case .platinum: [Color(hex: "E9F3FF"), Color(hex: "8FB2D6")]
        case .gold: [Color(hex: "FFE29A"), Color(hex: "D9962E")]
        case .silver: [Color(hex: "F2F4F7"), Color(hex: "98A3B1")]
        case .bronze: [Color(hex: "F0B48A"), Color(hex: "A4633A")]
        }
    }
    var gradient: LinearGradient { LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing) }
}

extension Certainty {
    var color: Color {
        switch self {
        case .confirmed: Palette.turquoise
        case .theory: Palette.lilac
        case .rumor: Palette.gold
        case .debunked: Palette.muted
        }
    }
}

enum Format {
    static func minutes(_ m: Int) -> String {
        m < 60 ? loc("\(m) min") : m % 60 == 0 ? "\(m / 60) h" : loc("\(m / 60) h \(m % 60) min")
    }
    static func hours(_ s: Double) -> String { "\(Int(s / 3600)) h" }
    static func character(_ p: String) -> String? {
        switch p {
        case "jason": "Jason"
        case "lucia": "Lucia"
        case "together": loc("Jason and Lucia together")
        default: nil
        }
    }
    static func category(_ c: String) -> (String, String) {
        switch c {
        case "paranormal": (loc("Paranormal"), "moon.stars")
        case "murders": (loc("Murders"), "drop")
        case "aliens": (loc("Aliens"), "antenna.radiowaves.left.and.right")
        case "conspiracy": (loc("Conspiracy"), "eye.trianglebadge.exclamationmark")
        case "puzzle": (loc("Puzzles"), "puzzlepiece")
        case "gta-reference": (loc("Other GTAs"), "car")
        case "rockstar-reference": (loc("Other Rockstar games"), "star")
        case "screen": (loc("Film and TV"), "film")
        case "ambient": (loc("Local stories"), "house.lodge")
        case "character": (loc("Characters"), "person")
        case "hidden-message": (loc("Hidden messages"), "text.magnifyingglass")
        case "creature": (loc("Creatures"), "pawprint")
        default: (loc("Secret"), "sparkle.magnifyingglass")
        }
    }
    static func number(_ v: Double, money: Bool = false) -> String {
        (money ? "$" : "") + v.formatted(.number.precision(.fractionLength(0)).locale(AppContext.locale))
    }
}

import Foundation
import CoreLocation

// Game content. The format is produced by tools/bundle.py from data/guides.

nonisolated struct Source: Codable, Hashable, Sendable {
    var title: String
    var url: String
}

nonisolated struct MapPoint: Codable, Hashable, Sendable {
    var x: Double
    var y: Double

    /// In-game metres in a straight line. One map unit is 32 m.
    func meters(to other: MapPoint) -> Double { hypot(x - other.x, y - other.y) * 32 }

    // The 1024-unit square sits inside an 8192 Web Mercator world, the same as the tiles.
    static let world = 8192.0
    static let margin = 3072.0

    var coordinate: CLLocationCoordinate2D {
        let mx = (x + Self.margin) / Self.world
        let my = (y + Self.margin) / Self.world
        return .init(latitude: atan(sinh(.pi * (1 - 2 * my))) * 180 / .pi, longitude: mx * 360 - 180)
    }

    init(x: Double, y: Double) { self.x = x; self.y = y }

    init(_ c: CLLocationCoordinate2D) {
        let s = sin(c.latitude * .pi / 180)
        x = (c.longitude + 180) / 360 * Self.world - Self.margin
        y = (0.5 - log((1 + s) / (1 - s)) / (4 * .pi)) * Self.world - Self.margin
    }
}

nonisolated struct Spot: Codable, Hashable, Sendable {
    var name: String
    var loc: String?
    var point: MapPoint?
    var precision: String?
    var indoors: Bool?
    var note: String?
}

nonisolated struct TimeWindow: Codable, Hashable, Sendable {
    var from: String
    var until: String
    var fromMinute: Int { Self.minutes(from) }
    var untilMinute: Int { Self.minutes(until) }
    var text: String { "\(from) – \(until)" }

    static func minutes(_ t: String) -> Int {
        let p = t.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? (p[0] * 60 + p[1]) % 1440 : 0
    }

    func includes(_ minute: Int) -> Bool {
        fromMinute <= untilMinute ? (fromMinute..<max(untilMinute, fromMinute + 1)).contains(minute)
                                   : (minute >= fromMinute || minute < untilMinute)
    }
}

nonisolated struct MissableStatus: Codable, Hashable, Sendable {
    var status: String
    var detail: String?
}

nonisolated struct Code: Codable, Hashable, Sendable {
    var what: String
    var value: String
}

nonisolated enum Metal: String, Codable, CaseIterable, Sendable {
    case platinum, gold, silver, bronze
    var name: String {
        switch self {
        case .platinum: loc("Platinum")
        case .gold: loc("Gold")
        case .silver: loc("Silver")
        case .bronze: loc("Bronze")
        }
    }
    /// "Bronze trophy". Xbox achievements have no metals.
    var label: String { AppContext.console == .xbox ? loc("Trophy") : loc("\(AppContext.language == .spanish ? name.lowercased() : name) trophy") }
}

nonisolated struct Trophy: Codable, Identifiable, Hashable, Sendable {
    nonisolated struct Step: Codable, Hashable, Sendable {
        var text: String
        /// In small type: the reason, a tip or where to begin. Never something mandatory.
        var help: String?
        var location: Spot?
    }
    nonisolated struct Counter: Codable, Hashable, Sendable {
        var goal: Double
        var unit: String
        var mapKind: String?
        var completionLine: String?
    }
    var id: String
    /// The official name in each language.
    var name: String
    var englishName: String
    /// Name of the official artwork: it does not change with the language and links the entry to PlayStation.
    var icon: String?
    var officialDescription: String
    var kind: Metal
    var hidden: Bool
    var group: String
    var whatToDo: String
    var subtleHint: String
    var guidance: String
    var spoilsStory: Bool
    var minChapter: Int?
    var character: String
    var difficulty: Int
    var minutes: Int?
    var minutesNote: String?
    /// What you need first, with where to get each thing in case you do not have it.
    var prerequisites: [Step]
    var missions: [String]
    var conditions: [String]
    var timeWindow: TimeWindow?
    var locations: [Spot]
    var mapKinds: [String]
    var steps: [Step]
    var fastestMethod: String?
    var mistakes: [String]
    var ifItDoesNotUnlock: [String]
    var missable: MissableStatus
    var counter: Counter?
    var related: [String]
    var verification: String
    var doubts: [String]
    var sources: [Source]
}

nonisolated struct CompletionLine: Codable, Identifiable, Hashable, Sendable {
    nonisolated struct Unlock: Codable, Hashable, Sendable { var chapter: Int?; var mission: String? }
    var id: String
    var order: Int
    var group: String
    var name: String
    var spanishName: String?
    /// The label exactly as the game's screen shows it in each language.
    var texts: [String]
    var goal: Double
    var total: Double?
    var unit: String
    var weight: Double?
    var weightNote: String?
    var unlocksAt: Unlock?
    var whereShown: String
    var whatCounts: String
    var howTo: [String]
    var tip: String?
    var mistakes: [String]
    var mapKinds: [String]
    /// Map kinds where each marked point adds one to this line.
    var countingKinds: [String]
    var trophies: [String]
    var minutes: Int?
    var verification: String
    var doubts: [String]
    var sources: [Source]
    var title: String { AppContext.language == .spanish ? spanishName ?? name : name }
    var isMoney: Bool { goal >= 10_000 }
}

nonisolated struct Challenge: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var group: String
    var name: String
    var whatToDo: String
    var tip: String?
}

nonisolated struct Mission: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var safeName: String?
    var chapter: Int?
    var order: Int
    var kind: String
    var chain: String?
    var character: String?
    var safeSummary: String
    var unlockedAfter: String?
    var unlocks: [String]
    var missable: MissableStatus
    var trophies: [String]
    var location: Spot?
    var nameSpoils: Bool
}

nonisolated struct Chapter: Codable, Identifiable, Hashable, Sendable {
    var number: Int
    var name: String
    var safeSummary: String
    var approxHours: String?
    var newFeatures: [String]
    var id: Int { number }
}

nonisolated struct Missable: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var safeName: String
    var chapter: Int?
    var warnAfter: String?
    var limit: String
    var whatToDo: String
    var affectsTrophy: Bool
    /// Trophies this can spoil, even if guides disagree on whether it really happens.
    var trophies: [String]?
    var affectsCompletion: Bool
    var verification: String
    var doubts: [String]
    var touchesTrophy: Bool { affectsTrophy || trophies?.isEmpty == false }
    var effect: String { touchesTrophy ? affectsTrophy && caveat == nil ? loc("Affects a trophy") : loc("May affect a trophy") : affectsCompletion ? loc("Affects 100%") : loc("Does not affect trophies or 100%") }
    /// What to know before trusting it, or nil if several sources agree.
    var caveat: String? { verification == "disputed" ? loc("Guides disagree") : verification == "single-source" ? loc("Only one source says so") : verification == "rumor" ? loc("Unconfirmed") : nil }
}

nonisolated enum Certainty: String, Codable, CaseIterable, Sendable {
    case confirmed, theory, rumor, debunked
    var name: String {
        switch self {
        case .confirmed: loc("Confirmed")
        case .theory: loc("Theory")
        case .rumor: loc("Rumor")
        case .debunked: loc("Debunked")
        }
    }
    var symbol: String {
        switch self {
        case .confirmed: "checkmark.seal.fill"
        case .theory: "lightbulb.fill"
        case .rumor: "ear.fill"
        case .debunked: "xmark.seal.fill"
        }
    }
}

nonisolated struct Stage: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var subtleHint: String
    var guidance: String
    var locations: [Spot]
    var timeWindow: TimeWindow?
    var steps: [String]
    var codes: [Code]
    var whatHappens: String?
    var verification: Certainty
}

/// A mystery with several stages or a single secret: the app treats them the same.
nonisolated struct Secret: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var isCase: Bool
    var name: String
    var safeName: String
    var category: String
    var status: String
    var verification: Certainty
    /// It is only on the open map, with a picture from the game: it exists, but nobody else has written about it.
    var singleSource: Bool
    var region: String?
    var area: String?
    var difficulty: Int
    var minutes: Int?
    var minChapter: Int?
    var character: String
    var spoilsStory: Bool
    var timeWindow: TimeWindow?
    var weather: String?
    var summary: String
    var requirements: [String]
    var subtleHint: String
    var guidance: String
    var stages: [Stage]
    var whatHappens: String?
    var after: String?
    var reward: String?
    var meaning: String?
    var theories: [String]
    var debunked: [String]
    var openQuestions: [String]
    var related: [String]
    var trophies: [String]
    var keywords: [String]
    var doubts: [String]
    var sources: [Source]

    var spots: [Spot] { stages.flatMap(\.locations) }
}

nonisolated struct TimedEvent: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var safeName: String
    var from: String
    var until: String
    var weather: String?
    var loc: String?
    var point: MapPoint?
    var whatHappens: String
    var verification: Certainty
    var timeWindow: TimeWindow { .init(from: from, until: until) }
}

nonisolated struct NewsItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var date: String
    var kind: String
    var title: String
    var text: String
    var spoilsStory: Bool
    var related: [String]
    var sources: [Source]
}

nonisolated struct GameCode: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var kind: String
    var what: String
    var safeWhat: String
    /// Empty when the code changes in every game: then only the clue helps.
    var value: String?
    var whereTheClueIs: String?
    /// The short list the number comes from when it changes in every game, and the ones other players have already seen.
    var possible: [String]
    var seenList: [String]
    var place: String?
    var region: String?
    var note: String?
    var loc: String?
    var point: MapPoint?
    var spoilsStory: Bool
    var verification: String
    var sources: [Source]
}

nonisolated struct Cheat: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var group: String
    var name: String
    var effect: String
    var arrows: String
    var howToUnlock: String?
}

/// Answers what people look for that does not exist under that name, instead of showing something similar without saying so.
nonisolated struct QuickAnswer: Codable, Hashable, Sendable {
    var words: [String]
    var text: String
    var secrets: [String]
}

nonisolated struct PlaceCategory: Codable, Identifiable, Hashable, Sendable {
    var k: String
    var n: String
    var g: String
    var color: String
    var completion: Bool
    var id: String { k }
    /// Groups of optional content. The group is stored in English and never shown.
    static let optional: Set<String> = ["Collectibles", "Activities", "Crime"]
}

/// A location on the map. The keys are short because there are more than eleven thousand.
nonisolated struct Place: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var k: String
    var x: Double
    var y: Double
    var lo: Double
    var la: Double
    var n: String
    var no: String?
    var t: String?
    /// The type in English, whatever the language: it is what splits the mixed kinds.
    var ty: String?
    var d: String?
    var ing: Int?
    var f: String?
    var z: String?
    var b: String?
    var ue: Int?
    var r: String?
    var ar: [[Double]]?
    var c: Int?

    var point: MapPoint { .init(x: x, y: y) }
    var coordinate: CLLocationCoordinate2D { .init(latitude: la, longitude: lo) }
    var area: String { [b, z].compactMap { $0 }.joined(separator: ", ") }
    var photo: URL? { f.flatMap { URL(string: "https://gta6.fbritoferreira.com/" + $0) } }
    var ultimateOnly: Bool { ue == 1 }
    var crossChecked: Bool { c == 1 }
    var inEnglish: Bool { ing == 1 }

    /// Name of the pin's drawing: the id without its final number.
    var pin: String {
        guard let i = id.lastIndex(of: "-"), Int(id[id.index(after: i)...]) != nil else { return "landmark" }
        return String(id[..<i])
    }

    static func == (a: Place, b: Place) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

nonisolated struct ContentPack: Codable, Sendable {
    var version: String
    var generated: String
    var trophies: [Trophy]
    var completion: [CompletionLine]
    var challenges: [Challenge]
    var missions: [Mission]
    var chapters: [Chapter]
    var missables: [Missable]
    var secrets: [Secret]
    var timedEvents: [TimedEvent]
    var news: [NewsItem]
    var codes: [GameCode]
    var cheats: [Cheat]
    var answers: [QuickAnswer]
    var realMinutesPerDay: Double
    /// Map marks that do not count towards 100%.
    var notCounted: [String]
}

extension Trophy {
    /// Hidden trophies outside the story and the odd ones are meant to be discovered: they are shown in levels, like the mysteries.
    nonisolated var hasHints: Bool { group == "odd" || (hidden && group != "story") }
    nonisolated var artwork: URL? { icon.flatMap { URL(string: "https://psnobj.prod.dl.playstation.net/psnobj/NPWR21085_00/\($0).png?w=256") } }
}

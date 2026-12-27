import Foundation
import NaturalLanguage
import Observation

nonisolated struct SearchResult: Identifiable, Hashable, Sendable {
    enum Variant: String, Sendable, CaseIterable { case secret, trophy, place, completion, code, mission }
    var variant: Variant
    var ref: String
    var title: String
    var detail: String
    var points: Double
    var id: String { variant.rawValue + "/" + ref }
}

/// Searches by words (with typos and synonyms) and by meaning, all on the phone.
actor SearchEngine {
    static let shared = SearchEngine()
    private struct IndexCard: Sendable {
        var variant: SearchResult.Variant
        var ref: String
        var title: String
        var detail: String
        var strong: Set<String>
        var every: Set<String>
        var phrase: String
        var minutes: [ClosedRange<Int>]
        var missable: Bool
        var vector: [Double]?
    }

    private var indexCards: [IndexCard] = []
    private var index: [String: [Int]] = [:]
    private var vocabulary: [String] = []
    private var answers: [QuickAnswer] = []
    private var meaning: NLEmbedding?
    private var language = SearchLanguage.current
    private var familyOf: [String: Set<String>] = [:]

    static func normalize(_ t: String) -> String { t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: AppContext.locale) }

    static func words(_ t: String, _ l: SearchLanguage = .current) -> [String] {
        normalize(t).split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !l.stopWords.contains($0) && ($0.count > 1 || $0.first!.isNumber || "jlmk".contains($0)) }.map(l.root)
    }

    static func clockTime(_ t: String) -> Int? { SearchLanguage.current.clockTime(normalize(t)) }

    func prepare(_ p: ContentPack, _ places: [Place], _ categories: [PlaceCategory]) {
        let l = SearchLanguage.current
        language = l
        meaning = NLEmbedding.sentenceEmbedding(for: AppContext.language == .english ? .english : .spanish)
        familyOf = l.families.reduce(into: [:]) { r, g in for p in g { r[l.root(p), default: []].formUnion(g.map(l.root)) } }
        var f: [IndexCard] = []
        func add(_ c: SearchResult.Variant, _ ref: String, _ title: String, _ detail: String, strong: String, rest: String, hours: [TimeWindow] = [], missable: Bool = false, vector: Bool = false) {
            let fu = Set(Self.words(title + " " + strong))
            let phrase = title + ". " + detail
            f.append(IndexCard(variant: c, ref: ref, title: title, detail: detail, strong: fu, every: fu.union(Self.words(rest)), phrase: phrase, minutes: hours.flatMap(Self.ranges), missable: missable, vector: vector ? meaning?.vector(for: phrase) : nil))
        }
        for s in p.secrets {
            add(.secret, s.id, s.name, s.summary, strong: s.keywords.joined(separator: " ") + " " + (s.region ?? ""), rest: [s.whatHappens, s.meaning, s.reward].compactMap { $0 }.joined(separator: " ") + " " + s.stages.flatMap { [$0.title, $0.guidance] + $0.steps + $0.locations.map(\.name) }.joined(separator: " "), hours: ([s.timeWindow] + s.stages.map(\.timeWindow)).compactMap { $0 }, vector: true)
        }
        for t in p.trophies {
            add(.trophy, t.id, t.name, t.whatToDo, strong: t.officialDescription + " " + t.englishName, rest: t.steps.map(\.text).joined(separator: " ") + " " + t.missions.joined(separator: " ") + (t.difficulty <= 3 ? " " + l.easyWords : ""), hours: [t.timeWindow].compactMap { $0 }, missable: t.missable.status != "no", vector: true)
        }
        for c in p.completion { add(.completion, c.id, c.title, c.whatCounts, strong: c.name, rest: c.howTo.joined(separator: " "), vector: true) }
        for m in p.missions { add(.mission, m.id, m.name, m.safeSummary, strong: m.chain ?? "", rest: "", missable: m.missable.status != "no") }
        for c in p.codes { add(.code, c.id, c.safeWhat, [c.region, c.place].compactMap { $0 }.joined(separator: ". "), strong: l.codeWords + " " + c.what, rest: "") }
        let cat = Dictionary(categories.map { ($0.k, $0.n) }, uniquingKeysWith: { a, _ in a })
        for l in places { add(.place, l.id, l.n, l.area, strong: [l.no, l.t].compactMap { $0 }.joined(separator: " "), rest: [l.d, l.area, cat[l.k]].compactMap { $0 }.joined(separator: " ")) }
        answers = p.answers
        indexCards = f
        index = [:]
        for (i, x) in f.enumerated() { for w in x.every { index[w, default: []].append(i) } }
        vocabulary = Array(index.keys)
    }

    private static func ranges(_ h: TimeWindow) -> [ClosedRange<Int>] {
        h.fromMinute <= h.untilMinute ? [h.fromMinute...h.untilMinute] : [h.fromMinute...1439, 0...h.untilMinute]
    }

    func search(_ text: String, only variants: Set<SearchResult.Variant>? = nil, limit: Int = 60) -> [SearchResult] {
        let query = Self.words(text)
        let clockTime = Self.clockTime(text)
        let wantsMissables = !Set(query).isDisjoint(with: language.missableWords)
        var p: [Int: Double] = [:], hits: [Int: Set<Int>] = [:]
        for (n, w) in query.enumerated() {
            if clockTime != nil, Int(w) != nil || language.timeWords.contains(w) { continue }
            var value: [String: Double] = [w: 1]
            for s in familyOf[w] ?? [] where s != w { value[s] = 0.75 }
            if index[w] == nil {
                for v in vocabulary {
                    if w.count >= 3, v.hasPrefix(w) { value[v] = max(value[v] ?? 0, 0.8) } else if w.count >= 5, abs(v.count - w.count) <= 2, Self.distance(w, v, cap: 2) <= (w.count > 7 ? 2 : 1) { value[v] = max(value[v] ?? 0, 0.6) }
                }
            } else if n == query.count - 1, w.count >= 3 {
                for v in vocabulary where v.hasPrefix(w) && v != w { value[v] = max(value[v] ?? 0, 0.5) }
            }
            var best: [Int: Double] = [:]
            for (v, weight) in value {
                guard let l = index[v] else { continue }
                let rarity = log(1 + Double(indexCards.count) / Double(l.count))
                for i in l { best[i] = max(best[i] ?? 0, weight * rarity * (indexCards[i].strong.contains(v) ? 2.2 : 1)) }
            }
            for (i, v) in best { p[i, default: 0] += v; hits[i, default: []].insert(n) }
        }
        let useful = Double(max(1, query.count))
        for (i, a) in hits { p[i]! *= 0.35 + pow(Double(a.count) / useful, 1.5) }
        // Meaning: helps when the name is not remembered.
        if query.count >= 2, let q = meaning?.vector(for: text) {
            for (i, f) in indexCards.enumerated() { if let v = f.vector { let c = Self.cosine(q, v); if c > 0.42 { p[i, default: 0] += (c - 0.42) * 22 } } }
        }
        if let h = clockTime { for (i, f) in indexCards.enumerated() where f.minutes.contains(where: { $0.contains(h) }) { p[i, default: 0] += 14 } }
        if wantsMissables { for (i, f) in indexCards.enumerated() where f.missable { p[i, default: 0] += 16 } }
        return p.compactMap { i, v in
            let f = indexCards[i]
            if let c = variants, !c.contains(f.variant) { return nil }
            let extra: Double = switch f.variant { case .secret, .trophy: 1.35; case .completion, .code: 1.15; case .mission: 1; case .place: 0.8 }
            return SearchResult(variant: f.variant, ref: f.ref, title: f.title, detail: f.detail, points: v * extra)
        }
        .sorted { ($0.points, $1.id) > ($1.points, $0.id) }
        .prefix(limit).map { $0 }
    }

    /// Things people often look for that do not exist under that name.
    func answer(_ text: String) -> QuickAnswer? {
        let q = Set(Self.words(text))
        return answers.first { r in !r.words.isEmpty && r.words.allSatisfy { g in g.split(separator: "|").contains { q.contains(language.root(String($0))) } } }
    }

    private static func cosine(_ a: [Double], _ b: [Double]) -> Double {
        var s = 0.0, x = 0.0, y = 0.0
        for i in 0..<min(a.count, b.count) { s += a[i] * b[i]; x += a[i] * a[i]; y += b[i] * b[i] }
        return x > 0 && y > 0 ? s / (x * y).squareRoot() : 0
    }

    static func distance(_ a: String, _ b: String, cap: Int) -> Int {
        let a = Array(a.utf8), b = Array(b.utf8)
        var f = Array(0...b.count)
        for i in 1...max(1, a.count) where !a.isEmpty {
            var d = f[0], m = i
            f[0] = i
            for j in 1...max(1, b.count) where !b.isEmpty {
                let t = f[j]
                f[j] = min(f[j] + 1, f[j - 1] + 1, d + (a[i - 1] == b[j - 1] ? 0 : 1))
                d = t
                m = min(m, f[j])
            }
            if m > cap { return cap + 1 }
        }
        return f[b.count]
    }
}

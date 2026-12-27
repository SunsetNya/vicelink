import Foundation
import Observation

/// Keeps the map and the community's discoveries up to date from the open sources the app uses.
@Observable
final class NewsFeed {
    private(set) var community: [NewsItem] = []
    private(set) var working = false
    private(set) var last: Date?
    private(set) var message: String?
    @ObservationIgnored private let file = AppFiles.base.appending(path: "news.json")

    private struct Saved: Codable { var community: [NewsItem]; var fingerprints: [String: String]; var last: Date? }
    @ObservationIgnored private var fingerprints: [String: String] = [:]

    private nonisolated static let map = "https://gta6.fbritoferreira.com/"
    private nonisolated static let notebook = "https://raw.githubusercontent.com/BeCyberNL/MysteriesOfLeonida/main/DISPATCHES.md"

    init() {
        if let d = try? Data(contentsOf: file), let g = try? JSONDecoder().decode(Saved.self, from: d) { community = g.community; fingerprints = g.fingerprints; last = g.last }
    }

    func latest(_ c: GameContent) -> [NewsItem] { (community + (c.pack?.news ?? [])).sorted { $0.date > $1.date } }
    func hasUnseen(_ p: SaveGame) -> Bool { community.contains { (Self.day($0.date) ?? .distantPast) > p.data.newsSeen } }
    nonisolated static func day(_ t: String) -> Date? { try? Date(t + "T12:00:00Z", strategy: .iso8601) }

    func refreshIfDue(_ c: GameContent) async {
        guard Date.now.timeIntervalSince(last ?? .distantPast) > 6 * 3600 else { return }
        await refresh(c)
    }

    func refresh(_ c: GameContent) async {
        guard !working else { return }
        working = true
        message = nil
        defer { working = false }
        var parts: [String] = []
        do {
            let n = try await Self.discoveries()
            if !n.isEmpty { community = n }
            let before = c.places.count
            if let (l, h) = try await Self.places(fingerprints, known: c.places) {
                fingerprints = h
                if let p = c.pack { c.apply(.init(pack: p, places: l, categories: c.categories)) }
                parts.append(l.count == before ? loc("Map updated") : loc("Map updated: \(l.count - before > 0 ? "+" : "")\(l.count - before) places"))
            }
            last = .now
            message = parts.isEmpty ? loc("Everything was up to date") : parts.joined(separator: ". ")
            if let j = try? JSONEncoder().encode(Saved(community: community, fingerprints: fingerprints, last: last)) { try? j.write(to: file, options: .atomic) }
        } catch { message = loc("Could not check: \(error.localizedDescription)") }
    }

    // MARK: mystery notebook (in English; the app translates it on the phone when needed)

    @concurrent
    private nonisolated static func discoveries() async throws -> [NewsItem] {
        let (d, r) = try await URLSession.shared.data(from: URL(string: notebook)!)
        guard (r as? HTTPURLResponse)?.statusCode == 200, let t = String(data: d, encoding: .utf8) else { return [] }
        return parseNotebook(t)
    }

    nonisolated static func parseNotebook(_ t: String) -> [NewsItem] {
        t.components(separatedBy: "\n## ").dropFirst().prefix(30).compactMap { b in
            let l = b.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            guard let c = l.first, let m = String(c).firstMatch(of: /^(\d{4}-\d{2}-\d{2}):\s*(.+?)(?:\s*\(\[file\].*)?$/) else { return nil }
            let bodyText = (l.count > 1 ? String(l[1]) : "").replacing(/\[([^\]]+)\]\([^)]+\)/) { String($0.1) }.trimmingCharacters(in: .whitespacesAndNewlines)
            return NewsItem(id: "notebook-\(m.1)-\(m.2.prefix(24))", date: String(m.1), kind: "community", title: String(m.2), text: bodyText, spoilsStory: true, related: [], sources: [Source(title: "Mysteries of Leonida (CC BY 4.0)", url: "https://github.com/BeCyberNL/MysteriesOfLeonida/blob/main/DISPATCHES.md")])
        }
    }

    // MARK: map

    private nonisolated struct Version: Decodable { var files: [String: String] }
    private nonisolated struct RawPlace: Decodable { var id: String; var kind: String; var x: Double; var y: Double; var name: String; var type: String?; var description: String?; var screenshot: String?; var edition: String?; var real_life: String?; var same_as: String?; var areas: [[Double]]? }
    private nonisolated struct SpanishTexts: Decodable { nonisolated struct Item: Decodable { var d: String? }; var types: [String: String]; var names: [String: String]; var items: [String: Item] }

    /// Only downloads when something has changed, and does not accept a listing that has suddenly lost places.
    @concurrent
    private nonisolated static func places(_ h: [String: String], known: [Place]) async throws -> ([Place], [String: String])? {
        let v = try JSONDecoder().decode(Version.self, from: try await download("mobile/version.json"))
        let files = ["data/locations.json", "data/places.json", "data/l10n-es.json"], fresh = v.files.filter { files.contains($0.key) }
        guard fresh != h, fresh.count == files.count else { return nil }
        async let a = download(files[0])
        async let b = download(files[1])
        async let c = download(files[2])
        let (la, pl, es) = try await (JSONDecoder().decode([RawPlace].self, from: a), JSONDecoder().decode([RawPlace].self, from: b), JSONDecoder().decode(SpanishTexts.self, from: c))
        let before = Dictionary(known.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x }), raw = la + pl.filter { $0.same_as == nil }
        guard raw.count > known.count * 9 / 10 else { return nil }
        // Both languages are stored, so that switching does not need the network.
        var chosen: [Place] = []
        for language in AppLanguage.allCases {
            let l = raw.map { q -> Place in
                let p = MapPoint(x: q.x, y: q.y), co = p.coordinate, e = before[q.id], english = (q.description ?? "").isEmpty ? nil : q.description
                // The area is inherited from the same point or from the nearest neighbor that already had one.
                let neighbor = e ?? known.lazy.filter { abs($0.x - q.x) < 6 && abs($0.y - q.y) < 6 }.min { $0.point.meters(to: p) < $1.point.meters(to: p) }
                var r = Place(id: q.id, k: q.kind, x: q.x, y: q.y, lo: co.longitude, la: co.latitude, n: q.name, t: q.type, ty: q.type, d: english, f: q.screenshot, z: neighbor?.z, b: neighbor?.b, ue: q.edition == nil ? nil : 1, r: q.real_life, ar: q.areas, c: e.flatMap { $0.point.meters(to: p) < 5 ? $0.c : nil })
                guard language == .spanish else { return r }
                let own = es.items[q.id]?.d
                r.n = es.names[q.name] ?? q.name
                r.no = r.n == q.name ? nil : q.name
                r.t = q.type.map { es.types[$0] ?? $0 }
                r.d = own ?? english
                r.ing = own == nil && english != nil ? 1 : nil
                return r
            }
            try JSONEncoder().encode(l).write(to: AppFiles.downloads.appending(path: "places.\(language.rawValue).json"), options: .atomic)
            if language == AppContext.language { chosen = l }
        }
        return (chosen, fresh)
    }

    private nonisolated static func download(_ r: String) async throws -> Data {
        let (d, x) = try await URLSession.shared.data(from: URL(string: map + r)!)
        guard (x as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }
}

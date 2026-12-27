import Foundation
import Observation

/// Everything the app knows about the game. It is loaded from the app and replaced by the downloaded copy when that one is newer.
@Observable
final class GameContent {
    private(set) var ready = false
    private(set) var failure: String?
    private(set) var pack: ContentPack?
    private(set) var places: [Place] = []
    private(set) var categories: [PlaceCategory] = []
    private(set) var placeById: [String: Place] = [:]
    private(set) var trophyById: [String: Trophy] = [:]
    private(set) var secretById: [String: Secret] = [:]
    private(set) var completionById: [String: CompletionLine] = [:]
    private(set) var categoryByKey: [String: PlaceCategory] = [:]
    private(set) var secretsByPlace: [String: [String]] = [:]
    private(set) var trophiesByPlace: [String: [String]] = [:]
    private(set) var countByKind: [String: Int] = [:]
    /// How many places are optional content: collectibles, activities and crime.
    private(set) var optionalKinds: Set<String> = []
    private(set) var totalOptional = 0
    private(set) var notCounted: Set<String> = []
    /// The map lists, sorted like the game's bar.
    private(set) var index: [MapShelf] = []
    @ObservationIgnored private var grid = PointGrid()
    /// Goes up whenever the data changes, so that search and the map are rebuilt.
    private(set) var revision = 0

    var trophies: [Trophy] { pack?.trophies ?? [] }
    var completion: [CompletionLine] { pack?.completion ?? [] }
    var secrets: [Secret] { pack?.secrets ?? [] }
    var cases: [Secret] { secrets.filter(\.isCase) }

    nonisolated struct Payload: Sendable {
        var pack: ContentPack
        var places: [Place]
        var categories: [PlaceCategory]
    }

    func load() async {
        do {
            let c = try await Self.read()
            apply(c)
            failure = nil
        } catch {
            failure = loc("The data could not be read: \(error.localizedDescription)")
        }
    }

    func apply(_ c: Payload) {
        pack = c.pack
        places = c.places
        categories = c.categories
        placeById = Dictionary(c.places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        trophyById = Dictionary(c.pack.trophies.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        secretById = Dictionary(c.pack.secrets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        completionById = Dictionary(c.pack.completion.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        categoryByKey = Dictionary(c.categories.map { ($0.k, $0) }, uniquingKeysWith: { a, _ in a })
        countByKind = Dictionary(c.places.map { ($0.k, 1) }, uniquingKeysWith: +)
        optionalKinds = Set(c.categories.filter { PlaceCategory.optional.contains($0.g) }.map(\.k))
        totalOptional = optionalKinds.reduce(0) { $0 + (countByKind[$1] ?? 0) }
        secretsByPlace = [:]
        for s in c.pack.secrets {
            for l in Set(s.spots.compactMap(\.loc)) { secretsByPlace[l, default: []].append(s.id) }
        }
        trophiesByPlace = [:]
        for t in c.pack.trophies {
            let locs = t.locations.compactMap(\.loc) + t.steps.compactMap { $0.location?.loc }
            for l in Set(locs) { trophiesByPlace[l, default: []].append(t.id) }
        }
        notCounted = Set(c.pack.notCounted)
        index = PlaceIndex.build(c.places, c.categories)
        grid = PointGrid(c.places.map(\.point))
        revision += 1
        ready = true
    }

    func point(for s: Spot) -> MapPoint? { s.loc.flatMap { placeById[$0]?.point } ?? s.point }

    /// What that part of the map is called, going by the nearest known place. Out at sea there is no name to give.
    func area(_ p: MapPoint) -> (neighborhood: String, district: String?)? {
        guard let i = grid.nearest(to: p, radius: 14, accepts: { places[$0].b != nil || places[$0].z != nil })?.index else { return nil }
        let l = places[i]
        return l.b.map { ($0, l.z) } ?? l.z.map { ($0, nil) }
    }

    // MARK: reading

    @concurrent
    nonisolated static func read() async throws -> Payload {
        let i = AppContext.language.rawValue
        async let p = decodeFile(ContentPack.self, "guides.\(i)")
        async let l = decodeFile([Place].self, "places.\(i)")
        async let c = decodeFile([PlaceCategory].self, "categories.\(i)")
        return try await Payload(pack: p, places: l, categories: c)
    }

    /// Prefers the downloaded copy; if it is damaged, goes back to the one in the app.
    @concurrent
    nonisolated static func decodeFile<T: Decodable & Sendable>(_ kind: T.Type, _ name: String) async throws -> T {
        let downloaded = AppFiles.downloads.appending(path: name + ".json")
        if let d = try? Data(contentsOf: downloaded), let v = try? JSONDecoder().decode(kind, from: d) { return v }
        guard let u = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "data") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: name])
        }
        return try JSONDecoder().decode(kind, from: Data(contentsOf: u))
    }
}

nonisolated enum AppFiles {
    static let base: URL = {
        let u = URL.applicationSupportDirectory.appending(path: "ViceLink", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static let downloads = folder("Downloads")
    static let maps = folder("Maps")
    static let photos = folder("Photos")

    private static func folder(_ n: String) -> URL {
        var u = base.appending(path: n, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        // It can be downloaded again: it takes no backup space.
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }
}

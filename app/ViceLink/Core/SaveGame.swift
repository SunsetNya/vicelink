import Foundation
import Observation

/// Where a piece of progress comes from. It is always shown next to the value.
nonisolated enum Origin: String, Codable, Sendable, CaseIterable {
    case psn, capture, manual, estimated
    var name: String {
        switch self {
        case .psn: loc("Synced with PlayStation")
        case .capture: loc("Read from a screenshot")
        case .manual: loc("Marked by you")
        case .estimated: loc("Estimated")
        }
    }
    var short: String {
        switch self {
        case .psn: "PSN"
        case .capture: loc("Screenshot")
        case .manual: loc("You")
        case .estimated: loc("Estimated")
        }
    }
    var symbol: String {
        switch self {
        case .psn: "arrow.triangle.2.circlepath"
        case .capture: "camera.viewfinder"
        case .manual: "hand.tap"
        case .estimated: "function"
        }
    }
    /// A reliable value is never overwritten by a less reliable one.
    var weight: Int {
        switch self {
        case .psn: 3
        case .capture: 2
        case .manual: 2
        case .estimated: 0
        }
    }
}

nonisolated struct Mark: Codable, Hashable, Sendable {
    var origin: Origin
    var date: Date
}

nonisolated struct Tally: Codable, Hashable, Sendable {
    var value: Double
    var total: Double?
    var origin: Origin
    var date: Date
}

nonisolated struct CustomMarker: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var note: String
    var color: String
    var point: MapPoint
    var date: Date = .now
}

/// The point you are heading to. There is only one, as in the game.
nonisolated struct MapDestination: Codable, Hashable, Sendable {
    var point: MapPoint
    var name: String
    var place: String?
}

/// Something that can be done: a trophy, a secret, a place or a line of the 100%.
nonisolated enum Goal: Codable, Hashable, Sendable, Identifiable {
    case trophy(String)
    case secret(String)
    case place(String)
    case completion(String)

    var id: String { key }
    var key: String {
        switch self {
        case .trophy(let i): "t/" + i
        case .secret(let i): "s/" + i
        case .place(let i): "l/" + i
        case .completion(let i): "c/" + i
        }
    }
}

nonisolated struct ActiveGoal: Codable, Hashable, Sendable, Identifiable {
    var goal: Goal
    var step: Int
    var date: Date
    var id: String { goal.key }
}

nonisolated struct PlaySession: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var start: Date
    var end: Date?
    var doneKeys: [String] = []
    var duration: TimeInterval { (end ?? .now).timeIntervalSince(start) }
}

nonisolated struct Reminder: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var dueDate: Date
}

nonisolated struct AppSettings: Codable, Hashable, Sendable {
    var hintLevel = 1
    var hideStory = true
    var ultimateEdition = false
    var keepScreenOn = true
    var dayMap = false
    var mapFollowsClock = true
    var largeText = false
    var hideDone = false
    var visibleKinds: Set<String> = ["easteregg", "waink", "flamingo", "card", "stunt", "safehouse"]
    var readCapturesEnabled = false
    var minutesPerDay: Double?
    /// nil follows the iPhone.
    var language: AppLanguage?
    var console: Console? = .playstation
}

nonisolated struct SaveData: Codable, Sendable {
    var version = 1
    var marks: [String: Mark] = [:]
    var tallies: [String: Tally] = [:]
    var favorites: Set<String> = []
    var notes: [String: String] = [:]
    var hints: [String: Int] = [:]
    var markers: [CustomMarker] = []
    var chapter = 1
    var chapterOrigin = Origin.manual
    var storyFinished = false
    var gamePercent: Tally?
    var gameSeconds: Tally?
    var clock = LeonidaClock.initial
    var position: MapPoint?
    var destination: MapDestination?
    var activeGoals: [ActiveGoal] = []
    var sessions: [PlaySession] = []
    var reminders: [Reminder] = []
    var settings = AppSettings()
    var welcomeSeen = false
    var readCaptures: Set<String> = []
    var newsSeen: Date = .distantPast
}

/// The user's save. It is stored automatically and atomically, and keeps the previous copy in case something fails.
@Observable
final class SaveGame {
    var data: SaveData {
        didSet {
            scheduleSave()
            if data.settings.language != oldValue.settings.language || data.settings.console != oldValue.settings.console { useContext() }
        }
    }
    /// Goes up when the language or the console changes, so the whole interface is written again.
    private(set) var wording = 0
    private(set) var justDone: String?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private let file: URL

    init(file: URL = AppFiles.base.appending(path: "save.json")) {
        self.file = file
        #if targetEnvironment(simulator)
        // Automated tests always start from scratch.
        let a = ProcessInfo.processInfo.arguments
        if a.contains("-clean") { for u in [file, file.appendingPathExtension("previous"), AppFiles.base.appending(path: "partida.json")] { try? FileManager.default.removeItem(at: u) } }
        #endif
        data = Self.read(file) ?? Self.read(file.appendingPathExtension("previous")) ?? Self.old() ?? SaveData()
        #if targetEnvironment(simulator)
        if a.contains("-skipWelcome") { data.welcomeSeen = true }
        if let i = a.firstIndex(of: "-console"), a.indices.contains(i + 1) { data.settings.console = Console(rawValue: a[i + 1]) }
        #endif
        AppContext.use(data.settings.language, data.settings.console ?? .playstation)
    }

    /// PlayStation sync, its screenshots and its advice only make sense there.
    var onPlayStation: Bool { (data.settings.console ?? .playstation) == .playstation }

    private func useContext() {
        AppContext.use(data.settings.language, data.settings.console ?? .playstation)
        wording += 1
    }

    // MARK: marks

    func isDone(_ key: String) -> Bool { data.marks[key] != nil }
    func isDone(_ o: Goal) -> Bool { isDone(o.key) }
    func mark(_ key: String) -> Mark? { data.marks[key] }

    func setMark(_ key: String, _ on: Bool, origin: Origin = .manual, date: Date = .now) {
        if on {
            if let m = data.marks[key], m.origin.weight >= origin.weight { return }
            data.marks[key] = Mark(origin: origin, date: date)
            justDone = key
            if let i = data.sessions.indices.last, data.sessions[i].end == nil, !data.sessions[i].doneKeys.contains(key) {
                data.sessions[i].doneKeys.append(key)
            }
        } else {
            data.marks[key] = nil
        }
    }

    func toggle(_ key: String) { setMark(key, !isDone(key)) }

    /// Marks a secret with its stages and its map points, or unmarks all of it.
    func markSecret(_ s: Secret, _ on: Bool, origin: Origin = .manual) {
        var d = data
        let keys = ["s/" + s.id] + s.stages.map { Self.stageKey(s.id, $0.id) } + s.spots.compactMap { $0.loc.map { "l/" + $0 } }
        for c in keys {
            if on { if d.marks[c] == nil { d.marks[c] = Mark(origin: origin, date: .now) } } else { d.marks[c] = nil }
        }
        data = d
        if on { markInSession("s/" + s.id) }
    }

    private func markInSession(_ key: String) {
        justDone = key
        if let i = data.sessions.indices.last, data.sessions[i].end == nil, !data.sessions[i].doneKeys.contains(key) {
            data.sessions[i].doneKeys.append(key)
        }
    }

    static func stageKey(_ secret: String, _ stage: String) -> String { "e/\(secret)/\(stage)" }

    func toggleStage(_ s: Secret, _ e: Stage) {
        let c = Self.stageKey(s.id, e.id)
        let on = !isDone(c)
        setMark(c, on)
        for l in e.locations.compactMap(\.loc) { setMark("l/" + l, on) }
        let every = s.stages.allSatisfy { isDone(Self.stageKey(s.id, $0.id)) }
        if every { setMark("s/" + s.id, true) } else if isDone("s/" + s.id) { setMark("s/" + s.id, false) }
    }

    func stagesDone(_ s: Secret) -> Int { s.stages.count { isDone(Self.stageKey(s.id, $0.id)) } }

    // MARK: tallies

    func tallyFor(_ key: String) -> Tally? { data.tallies[key] }

    func tally(_ key: String, _ value: Double, total: Double? = nil, origin: Origin) {
        if let c = data.tallies[key], c.origin.weight > origin.weight, c.value >= value { return }
        data.tallies[key] = Tally(value: value, total: total, origin: origin, date: .now)
    }

    /// Stores what a screenshot said and returns which lines changed.
    @discardableResult
    func apply(_ l: Reading, date: Date, without removed: Set<String> = []) -> [String] {
        var d = data, n: [String] = []
        if let p = l.percent, !removed.contains("total") { d.gamePercent = Tally(value: p, total: 100, origin: .capture, date: date); d.storyFinished = true }
        if let s = l.seconds, !removed.contains("tiempo") { d.gameSeconds = Tally(value: s, total: nil, origin: .capture, date: date) }
        for x in l.data where !removed.contains(x.line) {
            let k = "c/" + x.line
            if d.tallies[k]?.value != x.value { n.append(x.line) }
            d.tallies[k] = Tally(value: x.value, total: x.total, origin: .capture, date: date)
        }
        if let h = l.clockTime, !removed.contains("hora") { d.clock.put(Double(h)) }
        data = d
        return n
    }

    // MARK: help and spoilers

    func level(_ key: String) -> Int { max(data.hints[key] ?? 0, data.settings.hintLevel) }
    func reveal(_ key: String, _ level: Int) { data.hints[key] = level }

    /// Can something that happens in that chapter be shown without spoiling the story?
    func isSafe(chapter: Int?, spoils: Bool) -> Bool {
        guard data.settings.hideStory, spoils, !data.storyFinished else { return true }
        return (chapter ?? 99) < data.chapter
    }

    func raiseChapter(_ c: Int, origin: Origin) {
        guard c > data.chapter else { return }
        data.chapter = c
        data.chapterOrigin = origin
    }

    // MARK: active goals and session

    var activeGoal: ActiveGoal? { data.activeGoals.first }

    func activate(_ o: Goal) {
        var a = data.activeGoals.first { $0.goal == o } ?? ActiveGoal(goal: o, step: 0, date: .now)
        a.date = .now
        data.activeGoals.removeAll { $0.goal == o }
        data.activeGoals.insert(a, at: 0)
        if data.activeGoals.count > 45 { data.activeGoals.removeLast(data.activeGoals.count - 45) }
    }

    func seguir(_ list: [Goal]) {
        let now = Date.now
        let oldSteps = Dictionary(data.activeGoals.map { ($0.goal, $0.step) }, uniquingKeysWith: { a, _ in a })
        data.activeGoals = list.prefix(45).map { ActiveGoal(goal: $0, step: oldSteps[$0] ?? 0, date: now) }
    }

    func drop(_ o: Goal) { data.activeGoals.removeAll { $0.goal == o } }

    func setStep(_ o: Goal, _ p: Int) {
        guard let i = data.activeGoals.firstIndex(where: { $0.goal == o }) else { return }
        data.activeGoals[i].step = max(0, p)
        data.activeGoals[i].date = .now
    }

    var openPlaySession: PlaySession? { data.sessions.last.flatMap { $0.end == nil ? $0 : nil } }

    func openSession() {
        guard openPlaySession == nil else { return }
        data.sessions.append(PlaySession(start: .now))
    }

    func closeSession() {
        guard let i = data.sessions.indices.last, data.sessions[i].end == nil else { return }
        // A session shorter than a minute with nothing done does not count.
        if data.sessions[i].duration < 60, data.sessions[i].doneKeys.isEmpty { data.sessions.remove(at: i) } else { data.sessions[i].end = .now }
    }

    // MARK: saving

    private func scheduleSave() {
        pendingSave?.cancel()
        let d = data, a = file
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await Self.write(d, a)
        }
    }

    func saveNow() async {
        pendingSave?.cancel()
        await Self.write(data, file)
    }

    @concurrent
    nonisolated private static func write(_ d: SaveData, _ u: URL) async {
        guard let j = try? JSONEncoder().encode(d) else { return }
        let previous = u.appendingPathExtension("previous")
        if let v = try? Data(contentsOf: u), decodeSave(v) != nil {
            try? v.write(to: previous, options: .atomic)
        }
        try? j.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// The file of the first builds, with Spanish names. It is left where it is, as one more copy.
    nonisolated private static func old() -> SaveData? {
        ["partida.json", "partida.json.anterior"].lazy.compactMap { read(AppFiles.base.appending(path: $0)) }.first
    }

    nonisolated private static func read(_ u: URL) -> SaveData? {
        (try? Data(contentsOf: u)).flatMap(decodeSave)
    }

    /// A new version of the app may bring fields the saved game did not have: they get their default value and the rest is kept.
    nonisolated static func decodeSave(_ file: Data) -> SaveData? {
        let d = LegacySave.modernised(file) ?? file
        if let v = try? JSONDecoder().decode(SaveData.self, from: d) { return v }
        guard let g = try? JSONSerialization.jsonObject(with: d) as? [String: Any], g["marks"] is [String: Any], let f = try? JSONEncoder().encode(SaveData()), var b = try? JSONSerialization.jsonObject(with: f) as? [String: Any] else { return nil }
        for (k, v) in g {
            if let new = b[k] as? [String: Any], k == "settings", let old = v as? [String: Any] { b[k] = new.merging(old) { $1 } } else { b[k] = v }
        }
        return (try? JSONSerialization.data(withJSONObject: b)).flatMap { try? JSONDecoder().decode(SaveData.self, from: $0) }
    }

    func backup() throws -> URL {
        let u = URL.temporaryDirectory.appending(path: "ViceLink-\(Date.now.formatted(.iso8601.year().month().day())).json")
        try JSONEncoder().encode(data).write(to: u, options: .atomic)
        return u
    }

    func restore(from u: URL) throws {
        let access = u.startAccessingSecurityScopedResource()
        defer { if access { u.stopAccessingSecurityScopedResource() } }
        guard let d = try Self.decodeSave(Data(contentsOf: u)) else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }

    func eraseAll() { data = SaveData(); data.welcomeSeen = true }
}

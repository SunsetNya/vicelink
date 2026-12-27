import Foundation
import Observation
import UserNotifications

nonisolated struct PSNTrophy: Codable, Hashable, Sendable, Identifiable {
    var id: Int
    var guideID: String?
    var spanishName: String
    var englishName: String
    var spanishDetail: String?
    var englishDetail: String?
    var kind: Metal
    var hidden: Bool
    var icon: URL?
    var earned: Bool
    var date: Date?
    var rarity: Double?
    var progressValue: Double?
    var target: Double?
    var name: String { AppContext.language == .english ? englishName : spanishName }
    var detail: String? { AppContext.language == .english ? englishDetail : spanishDetail }
}

/// Sony sends some numbers as text and others as numbers.
nonisolated struct FlexibleNumber: Decodable, Sendable {
    var v: Double?
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        v = (try? c.decode(Double.self)) ?? (try? c.decode(String.self)).flatMap(Double.init)
    }
}

nonisolated struct PSNState: Codable, Sendable {
    var username: String?
    var avatar: URL?
    var plus = false
    var game: String?
    var percent: Int?
    var trophies: [PSNTrophy] = []
    var playedSeconds: Double?
    var firstPlayed: Date?
    var lastPlayed: Date?
    var lastSync: Date?
    var listVersion: String?
    var definitions: [PSNDefinition] = []
    var profileSeen: Date?
}

nonisolated struct PSNDefinition: Codable, Sendable, Hashable {
    var id: Int
    var hidden: Bool
    var kind: Metal
    var spanishName: String
    var englishName: String
    var spanishDetail: String?
    var englishDetail: String?
    var icon: URL?
    var target: Double?
}

/// Brings in the profile, trophies and play time, and reports anything new. If PlayStation fails, the last real data is kept with its date.
@Observable
final class PSNSync {
    private(set) var status: PSNState
    private(set) var connected = false
    private(set) var working = false
    private(set) var failure: String?
    /// Trophies that have just arrived; the interface celebrates them and empties the list.
    var newTrophies: [PSNTrophy] = []
    /// Removed by its number and not as "the first one": the celebration can ask for this twice, when tapped and when it leaves on its own.
    func celebrated(_ t: PSNTrophy) { newTrophies.removeAll { $0.id == t.id } }
    @ObservationIgnored private let file = AppFiles.base.appending(path: "psn.json")
    /// GTA VI on PS5: its three editions and its store number.
    private nonisolated static let editions = "PPSA01547_00,PPSA29660_00,PPSA38500_00"
    nonisolated static let conceptID = 10_000_730

    init() {
        status = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PSNState.self, from: $0) } ?? PSNState()
    }

    var earnedIDs: Set<String> { Set(status.trophies.filter(\.earned).compactMap(\.guideID)) }
    var hasData: Bool { !status.trophies.isEmpty }
    func trophy(_ guideID: String) -> PSNTrophy? { status.trophies.first { $0.guideID == guideID } }
    var progressValues: [String: Double] {
        Dictionary(status.trophies.compactMap { t in t.guideID.flatMap { f in t.progressValue.map { (f, $0) } } }, uniquingKeysWith: { a, _ in a })
    }

    func check() async { connected = await PSNClient.shared.connected }

    func signIn(code: String, pass: String?, expires: Date?, _ c: GameContent, _ p: SaveGame) async {
        do {
            try await PSNClient.shared.signIn(code: code, pass: pass, expires: expires)
            connected = true
            await sync(c, p, notify: false)
        } catch { failure = error.localizedDescription }
    }

    func signOut() async {
        await PSNClient.shared.signOut()
        await SonyPage.forget()
        connected = false
        status = PSNState()
        failure = nil
        try? FileManager.default.removeItem(at: file)
    }

    /// If it synced a moment ago, PlayStation is left alone.
    func syncIfDue(_ c: GameContent, _ p: SaveGame, every: TimeInterval = 600) async {
        await check()
        guard p.onPlayStation, connected, !working, Date.now.timeIntervalSince(status.lastSync ?? .distantPast) > every else { return }
        await sync(c, p)
    }

    func sync(_ c: GameContent, _ p: SaveGame, notify: Bool = true) async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            let before = status
            var e = status
            if e.username == nil || Date.now.timeIntervalSince(e.profileSeen ?? .distantPast) > 86400 { try? await Self.profile(&e) }
            let title = try await Self.findGame()
            e.game = title.npCommunicationId
            e.percent = title.progress
            // The list version comes with the player's trophies, not with the game summary.
            let mine = try await PSNClient.shared.read(EarnedTrophies.self, "\(PSNClient.mobileAPI)/trophy/v1/users/me/\(Self.route(title))")
            if e.definitions.isEmpty || e.listVersion != mine.trophySetVersion {
                e.definitions = try await Self.definitions(title)
                e.listVersion = mine.trophySetVersion
            }
            e.trophies = Self.trophies(mine.trophies, e.definitions, indexCards: c.trophies)
            try? await Self.hours(&e)
            e.lastSync = .now
            status = e
            failure = nil
            if let j = try? JSONEncoder().encode(e) { try? j.write(to: file, options: .atomic) }
            apply(to: p, c)
            if before.lastSync != nil {
                let already = Set(before.trophies.filter(\.earned).map(\.id))
                let n = e.trophies.filter { $0.earned && !already.contains($0.id) }
                newTrophies += n
                if notify { for t in n { await Self.postNotification(t) } }
            }
        } catch let f as PSNError {
            if case .expired = f { connected = false }
            failure = f.localizedDescription
        } catch is DecodingError {
            failure = loc("PlayStation has changed its data format. Your saved progress is safe.")
        } catch { failure = error.localizedDescription }
    }

    /// What the trophies tell us: the chapter you are on and the marks of each entry.
    private func apply(to p: SaveGame, _ c: GameContent) {
        for t in status.trophies where t.earned {
            guard let f = t.guideID else { continue }
            p.setMark("t/" + f, true, origin: .psn, date: t.date ?? .now)
        }
        let g = earnedIDs
        for (f, cap) in [("paradise-lost", 2), ("t-s-ass-drug-money", 3), ("vice-city-baby", 4), ("top-of-the-world-ma", 5)] where g.contains(f) { p.raiseChapter(cap, origin: .psn) }
        if g.contains("you-gotta-know-when-to-get-off"), !p.data.storyFinished {
            p.raiseChapter(c.pack?.chapters.count ?? 5, origin: .psn)
            p.data.storyFinished = true
        }
        for t in status.trophies { if let f = t.guideID, let v = t.progressValue { p.tally("t/" + f, v, total: t.target, origin: .psn) } }
        // The counter of a trophy that measures the same as a line of the 100% also updates that line.
        for t in c.trophies {
            if let l = t.counter?.completionLine, let v = trophy(t.id)?.progressValue, v > (p.tallyFor("c/" + l)?.value ?? 0) { p.tally("c/" + l, v, origin: .psn) }
        }
    }

    #if targetEnvironment(simulator)
    /// The tests have no PlayStation account: this follows the same path as a trophy that has just arrived.
    func simulate(_ guideID: String, _ c: GameContent, _ p: SaveGame) {
        if status.trophies.isEmpty { status.trophies = c.trophies.enumerated().map { PSNTrophy(id: $0.offset, guideID: $0.element.id, spanishName: $0.element.name, englishName: $0.element.englishName, spanishDetail: $0.element.officialDescription, englishDetail: $0.element.officialDescription, kind: $0.element.kind, hidden: $0.element.hidden, icon: $0.element.artwork, earned: false, rarity: 12.5) } }
        guard let i = status.trophies.firstIndex(where: { $0.guideID == guideID }) else { return }
        status.trophies[i].earned = true
        status.trophies[i].date = .now
        apply(to: p, c)
        newTrophies.append(status.trophies[i])
    }
    #endif

    // MARK: requests

    private nonisolated struct ByTitle: Decodable, Sendable { nonisolated struct T: Decodable, Sendable { var trophyTitles: [TitleEntry] }; var titles: [T] }
    private nonisolated struct TitleList: Decodable, Sendable { var trophyTitles: [TitleEntry]; var nextOffset: Int? }
    nonisolated struct TitleEntry: Decodable, Sendable { var npServiceName: String; var npCommunicationId: String; var trophyTitleName: String; var progress: Int }
    private nonisolated struct Definitions: Decodable, Sendable { var trophies: [Definition] }
    private nonisolated struct Definition: Decodable, Sendable { var trophyId: Int; var trophyHidden: Bool?; var trophyType: String; var trophyName: String?; var trophyDetail: String?; var trophyIconUrl: String?; var trophyProgressTargetValue: FlexibleNumber? }
    private nonisolated struct EarnedTrophies: Decodable, Sendable { var trophySetVersion: String?; var trophies: [EarnedTrophy] }
    private nonisolated struct EarnedTrophy: Decodable, Sendable { var trophyId: Int; var earned: Bool; var earnedDateTime: String?; var trophyEarnedRate: FlexibleNumber?; var progress: FlexibleNumber?; var trophyProgressTargetValue: FlexibleNumber? }
    private nonisolated struct MyAccount: Decodable, Sendable { var accountId: String }
    private nonisolated struct Profile: Decodable, Sendable { nonisolated struct Avatar: Decodable, Sendable { var size: String; var url: String }; var onlineId: String; var avatars: [Avatar]?; var isPlus: Bool? }
    private nonisolated struct PlayedGames: Decodable, Sendable { nonisolated struct Game: Decodable, Sendable { nonisolated struct Concept: Decodable, Sendable { var id: Int? }; var name: String; var concept: Concept?; var playDuration: String?; var firstPlayedDateTime: String?; var lastPlayedDateTime: String? }; var titles: [Game] }

    private nonisolated static func findGame() async throws -> TitleEntry {
        if let r = try? await PSNClient.shared.read(ByTitle.self, "\(PSNClient.mobileAPI)/trophy/v1/users/me/titles/trophyTitles?npTitleIds=\(editions)", language: "en-US"), let t = r.titles.flatMap(\.trophyTitles).max(by: { $0.progress < $1.progress }) { return t }
        var from = 0
        for _ in 0..<4 {
            let t = try await PSNClient.shared.read(TitleList.self, "\(PSNClient.mobileAPI)/trophy/v1/users/me/trophyTitles?limit=200&offset=\(from)", language: "en-US")
            if let x = t.trophyTitles.first(where: { $0.npCommunicationId == "NPWR21085_00" || key($0.trophyTitleName) == "grandtheftautovi" }) { return x }
            guard let s = t.nextOffset, s > from else { break }
            from = s
        }
        throw PSNError.noGame
    }

    private nonisolated static func route(_ j: TitleEntry) -> String { "npCommunicationIds/\(j.npCommunicationId)/trophyGroups/all/trophies?npServiceName=\(j.npServiceName)" }

    /// The official names, in Spanish and English. They are only requested when Sony changes the list.
    private nonisolated static func definitions(_ j: TitleEntry) async throws -> [PSNDefinition] {
        let es = try await PSNClient.shared.read(Definitions.self, "\(PSNClient.mobileAPI)/trophy/v1/\(route(j))", language: "es-ES").trophies
        let en = try await PSNClient.shared.read(Definitions.self, "\(PSNClient.mobileAPI)/trophy/v1/\(route(j))", language: "en-US").trophies
        let english = Dictionary(en.map { ($0.trophyId, $0) }, uniquingKeysWith: { a, _ in a })
        return es.map { t in
            let metal: Metal = switch t.trophyType { case "platinum": .platinum; case "gold": .gold; case "silver": .silver; default: .bronze }
            let n = english[t.trophyId]?.trophyName ?? t.trophyName ?? ""
            return PSNDefinition(id: t.trophyId, hidden: t.trophyHidden ?? false, kind: metal, spanishName: t.trophyName ?? n, englishName: n, spanishDetail: t.trophyDetail, englishDetail: english[t.trophyId]?.trophyDetail, icon: t.trophyIconUrl.flatMap { URL(string: $0) }, target: t.trophyProgressTargetValue?.v)
        }
    }

    private nonisolated static func trophies(_ mine: [EarnedTrophy], _ d: [PSNDefinition], indexCards: [Trophy]) -> [PSNTrophy] {
        let mineById = Dictionary(mine.map { ($0.trophyId, $0) }, uniquingKeysWith: { a, _ in a })
        let byIcon = Dictionary(indexCards.compactMap { f in f.icon.map { ($0, f.id) } }, uniquingKeysWith: { a, _ in a }), byName = Dictionary(indexCards.map { (key($0.englishName), $0.id) }, uniquingKeysWith: { a, _ in a })
        return d.map { t in
            let g = mineById[t.id], earned = g?.earned ?? false, target = t.target ?? g?.trophyProgressTargetValue?.v
            // Sony's artwork does not change with the language; the name is the fallback.
            let guideID = t.icon.flatMap { byIcon[$0.deletingPathExtension().lastPathComponent] } ?? byName[key(t.englishName)]
            // Once it is earned Sony stops sending the counter: it is complete, not at zero.
            return PSNTrophy(id: t.id, guideID: guideID, spanishName: t.spanishName, englishName: t.englishName, spanishDetail: t.spanishDetail, englishDetail: t.englishDetail, kind: t.kind, hidden: t.hidden, icon: t.icon, earned: earned, date: g?.earnedDateTime.flatMap(date), rarity: g?.trophyEarnedRate?.v, progressValue: earned ? target : g?.progress?.v, target: target)
        }
    }

    /// Names carry quotes, ellipses and asterisks that change with the source: only the letters are compared.
    nonisolated static func key(_ t: String) -> String { String(t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }) }

    private nonisolated static func profile(_ e: inout PSNState) async throws {
        let c = try await PSNClient.shared.read(MyAccount.self, "https://dms.api.playstation.com/api/v1/devices/accounts/me")
        let p = try await PSNClient.shared.read(Profile.self, "\(PSNClient.mobileAPI)/userProfile/v1/internal/users/\(c.accountId)/profiles")
        e.username = p.onlineId
        e.plus = p.isPlus ?? false
        e.profileSeen = .now
        let order = ["xl", "l", "m", "s"]
        e.avatar = p.avatars?.min { (order.firstIndex(of: $0.size) ?? 9) < (order.firstIndex(of: $1.size) ?? 9) }.flatMap { URL(string: $0.url.replacing("http://", with: "https://")) }
    }

    private nonisolated static func hours(_ e: inout PSNState) async throws {
        let r = try await PSNClient.shared.read(PlayedGames.self, "\(PSNClient.mobileAPI)/gamelist/v2/users/me/titles?categories=ps5_native_game&limit=50&offset=0", language: "en-US")
        guard let j = r.titles.first(where: { $0.concept?.id == conceptID || key($0.name) == "grandtheftautovi" }) else { return }
        e.playedSeconds = j.playDuration.flatMap(duration)
        e.firstPlayed = j.firstPlayedDateTime.flatMap(date)
        e.lastPlayed = j.lastPlayedDateTime.flatMap(date)
    }

    nonisolated static func date(_ t: String) -> Date? {
        try? Date(t.replacing(/\.\d+/, with: ""), strategy: .iso8601)
    }

    /// "PT243H18M48S" in seconds.
    nonisolated static func duration(_ t: String) -> Double? {
        guard let m = t.wholeMatch(of: /P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)(?:\.\d+)?S)?/) else { return nil }
        let n = [m.1, m.2, m.3, m.4].map { $0.flatMap { Double($0) } ?? 0 }
        return n[0] * 86400 + n[1] * 3600 + n[2] * 60 + n[3]
    }

    private nonisolated static func postNotification(_ t: PSNTrophy) async {
        let c = UNMutableNotificationContent()
        c.title = "\(t.kind.label): \(t.name)"
        c.body = t.detail ?? loc("It is already on your list.")
        c.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "trophy-\(t.id)", content: c, trigger: nil))
    }
}

import Foundation

/// What the user asks for before playing.
nonisolated enum PlanFocus: String, CaseIterable, Identifiable, Codable, Sendable {
    case platinum, easyOnes, secrets, explore, area, completion
    var id: String { rawValue }
    var name: String {
        switch self {
        case .platinum: loc("Platinum as soon as possible")
        case .easyOnes: loc("Easy trophies")
        case .secrets: loc("Discover secrets")
        case .explore: loc("Explore at my own pace")
        case .area: loc("Finish a region")
        case .completion: loc("Raise my 100%")
        }
    }
    var symbol: String {
        switch self {
        case .platinum: "trophy"
        case .easyOnes: "bolt"
        case .secrets: "eye"
        case .explore: "binoculars"
        case .area: "map"
        case .completion: "chart.pie"
        }
    }
}

nonisolated struct PlanRequest: Codable, Hashable, Sendable {
    var minutes: Int?
    var focusKind: PlanFocus = .platinum
    var region: String?
}

nonisolated struct Stop: Identifiable, Hashable, Sendable {
    var goal: Goal
    var title: String
    var reason: String
    var minutes: Double
    var travelMinutes: Double
    var point: MapPoint?
    var alsoCounts: [String]
    var id: String { goal.key }
}

nonisolated struct Plan: Hashable, Sendable {
    var stops: [Stop]
    var route: RoadRoute?
    var minutes: Int { Int(stops.reduce(0) { $0 + $1.minutes + $1.travelMinutes }.rounded(.up)) }
    var skippedByChapter: Int
}

/// A snapshot of everything planning needs, so it can be worked out off the main thread.
nonisolated struct PlayerSituation: Sendable {
    var trophies: [Trophy]
    var completion: [CompletionLine]
    var secrets: [Secret]
    var places: [Place]
    var pointFor: [String: MapPoint]
    var notCounted: Set<String> = []
    var doneKeys: Set<String>
    var earnedTrophies: Set<String>
    var tallies: [String: Tally]
    var psnProgress: [String: Double]
    var chapter: Int
    var storyFinished: Bool
    var spoilerFree: Bool
    var ultimate: Bool
    var position: MapPoint?
    var gameMinute: Int?
}

nonisolated enum Planner {
    private struct Candidate {
        var goal: Goal
        var title: String
        var reason: String
        var minutes: Double
        var value: Double
        var point: MapPoint?
        var alsoCounts: [String] = []
        var loc: String?
    }

    /// Average time, in minutes, for a collectible of each kind once you are there.
    private static let cost: [String: Double] = ["flamingo": 0.6, "card": 1, "waink": 0.5, "magazine": 1, "hoop": 0.7, "bridge": 1.2, "stunt": 1.5, "knife": 2, "basejump": 3, "meditation": 2, "underwater": 4, "playlist": 1, "bookswap": 1, "treasure": 6, "store": 2, "smash": 4, "bank": 8, "gang": 8, "payday": 5, "race": 7, "drone": 4, "range": 12, "arcade": 5, "watch": 2, "easteregg": 4]

    @concurrent
    static func suggest(_ p: PlanRequest, _ s: PlayerSituation) async -> Plan {
        var late = 0
        var c: [Candidate] = []
        let available = p.minutes.map(Double.init) ?? 90
        func availability(_ cap: Int?) -> Bool { s.storyFinished || (cap ?? 1) <= s.chapter }

        // Trophies still to earn
        let pending = s.trophies.filter { !s.earnedTrophies.contains($0.id) && !s.doneKeys.contains("t/" + $0.id) && $0.kind != .platinum }
        for t in pending {
            guard availability(t.minChapter) else { late += 1; continue }
            // Between those two missions the couple cannot be seen together in public: these three cannot be done.
            if ["hot-together", "retail-therapy", "personal-best"].contains(t.id), s.doneKeys.contains("q/making-gainz"), !s.doneKeys.contains("q/vcia-takedown"), !s.storyFinished { late += 1; continue }
            if s.spoilerFree, t.spoilsStory, !s.storyFinished, (t.minChapter ?? 99) >= s.chapter { continue }
            var remaining = 1.0
            if let k = t.counter, let v = s.psnProgress[t.id] ?? s.tallies["t/" + t.id]?.value, k.goal > 0 { remaining = max(0.05, 1 - v / k.goal) }
            let min = Double(max(2, t.minutes ?? 60)) * remaining
            var value = 40.0 / (1 + Double(t.difficulty) * 0.35)
            if remaining < 0.35 { value *= 1.5 }
            if t.missable.status != "no" { value *= 1.8 }
            switch p.focusKind {
            case .platinum: value *= 1.6
            case .easyOnes: value *= t.difficulty <= 3 && min <= 45 ? 2.6 : 0.15
            case .secrets, .explore: value *= t.group == "odd" ? 1 : 0.2
            case .area: value *= 0.7
            case .completion: value *= t.counter?.completionLine != nil || !t.mapKinds.isEmpty ? 1.3 : 0.4
            }
            let spots = (t.locations + t.steps.compactMap(\.location)).compactMap { point($0, s) }
            var whereText = spots.first
            if let a = s.position { whereText = spots.min { $0.meters(to: a) < $1.meters(to: a) } }
            let reason = t.missable.status != "no" ? loc("Better not leave it for later") : remaining < 0.35 ? loc("You're nearly there") : t.difficulty <= 3 ? loc("Quick and easy") : t.related.isEmpty ? loc("Counts towards the platinum") : loc("Progresses \(t.related.count) others at once")
            c.append(Candidate(goal: .trophy(t.id), title: t.name, reason: reason, minutes: min, value: value, point: whereText, alsoCounts: t.related))
        }

        // Secrets
        if [.secrets, .explore, .area].contains(p.focusKind) || available > 60 {
            for x in s.secrets where !s.doneKeys.contains("s/" + x.id) && x.verification == .confirmed && x.status != "unsolved" {
                guard availability(x.minChapter) else { late += 1; continue }
                if s.spoilerFree, x.spoilsStory, !s.storyFinished { continue }
                if p.focusKind == .area, let r = p.region, !([x.region, x.area].compactMap { $0 }.joined(separator: " ")).localizedCaseInsensitiveContains(r) { continue }
                var value = (x.isCase ? 26.0 : 12.0) * ([.secrets, .explore].contains(p.focusKind) ? 1.7 : 0.35)
                if let h = x.timeWindow, let m = s.gameMinute { value *= h.includes(m) ? 2 : 0.8 }
                if !x.trophies.isEmpty { value *= 1.4 }
                c.append(Candidate(goal: .secret(x.id), title: x.safeName, reason: x.timeWindow.map { loc("Between \($0.text), in-game time") } ?? (x.isCase ? loc("A case with a story") : loc("A secret nearby")), minutes: Double(x.minutes ?? (x.isCase ? 30 : 6)), value: value, point: x.spots.compactMap { point($0, s) }.first, loc: x.spots.first?.loc))
            }
        }

        // Collectibles that still count towards 100% or a trophy
        var useful: [String: (Double, String)] = [:], markedCount: [String: Int] = [:]
        for l in s.places where s.doneKeys.contains("l/" + l.id) && !s.notCounted.contains(l.id) { markedCount[l.k, default: 0] += 1 }
        for l in s.completion {
            let doneKeys = l.countingKinds.reduce(0) { $0 + (markedCount[$1] ?? 0) }
            let v = max(s.tallies["c/" + l.id]?.value ?? 0, Double(doneKeys))
            guard v < l.goal, !l.isMoney, availability(l.unlocksAt?.chapter) else { continue }
            for k in l.countingKinds { useful[k] = (max(useful[k]?.0 ?? 0, 1 + (l.trophies.isEmpty ? 0 : 0.6)), l.title) }
        }
        if p.focusKind != .easyOnes {
            for l in s.places {
                guard let u = useful[l.k], !s.notCounted.contains(l.id), !s.doneKeys.contains("l/" + l.id), s.ultimate || !l.ultimateOnly else { continue }
                if p.focusKind == .area, let r = p.region, !l.area.localizedCaseInsensitiveContains(r) { continue }
                let mult: Double = switch p.focusKind { case .completion: 1.5; case .area: 1.6; case .explore: 0.9; case .platinum: 0.55; default: 0.3 }
                c.append(Candidate(goal: .place(l.id), title: l.n, reason: u.1, minutes: cost[l.k] ?? 2, value: 4 * u.0 * mult, point: l.point, loc: l.id))
            }
        }

        // Time rules. The cap only prevents endless lists: a collectible takes a minute and more than thirty fit in an hour.
        let stops = await pick(c, available: available, from: s.position, cap: p.minutes == nil ? 10 : 45)
        let points = ([s.position].compactMap { $0 } + stops.compactMap(\.point))
        return Plan(stops: stops, route: await Gps.shared.route(through: points), skippedByChapter: late)
    }

    private static func point(_ u: Spot, _ s: PlayerSituation) -> MapPoint? { u.loc.flatMap { s.pointFor[$0] } ?? u.point }

    /// Keeps picking what gives the most per minute, travel included; then sorts the stops to avoid going in circles.
    private static func pick(_ all: [Candidate], available: Double, from: MapPoint?, cap: Int) async -> [Stop] {
        var remainingCount = all.sorted { $0.value / $0.minutes > $1.value / $1.minutes }
        // With thousands of collectibles it is enough to look at the best of each kind and the nearest ones.
        if remainingCount.count > 900 {
            let near = from.map { d in remainingCount.filter { $0.point.map { $0.meters(to: d) < 4000 } ?? true } } ?? remainingCount
            remainingCount = Array(remainingCount.prefix(300)) + near.prefix(600)
            var v = Set<String>()
            remainingCount = remainingCount.filter { v.insert($0.goal.key).inserted }
        }
        var picked: [Candidate] = [], used = 0.0, here = from
        while picked.count < cap, used < available {
            var best: (Int, Double, Double)?
            for (i, x) in remainingCount.enumerated() {
                let travel = travelTime(here, x.point)
                let total = x.minutes + travel
                // Something long can be started without being finished, but only if there is nothing better.
                guard used + total <= available * 1.15 || (picked.isEmpty && x.value > 15) else { continue }
                let r = x.value / (total + 0.8)
                if r > (best?.1 ?? 0) { best = (i, r, total) }
            }
            guard let m = best else { break }
            let x = remainingCount.remove(at: m.0)
            picked.append(x)
            used += m.2
            if let p = x.point { here = p }
        }
        // Travel is first estimated and then measured by road: if it runs over the time, whatever gives the least goes out.
        while true {
            let r = await measure(twoOpt(picked, from), from), total = r.reduce(0) { $0 + $1.minutes + $1.travelMinutes }
            guard total > available * 1.08, picked.count > 1 else { return r }
            let leftover = max(1, min(picked.count - 1, Int((total - available) / (total / Double(picked.count)))))
            let worst = Set(picked.sorted { $0.value / ($0.minutes + 1) < $1.value / ($1.minutes + 1) }.prefix(leftover).map(\.goal.key))
            picked.removeAll { worst.contains($0.goal.key) }
        }
    }

    private static func measure(_ l: [Candidate], _ from: MapPoint?) async -> [Stop] {
        var r: [Stop] = [], before = from
        for x in l {
            var travel = travelTime(before, x.point)
            if let a = before, let b = x.point, let g = await Gps.shared.route(from: a, to: b) { travel = g.seconds / 60 }
            r.append(Stop(goal: x.goal, title: x.title, reason: x.reason, minutes: x.minutes, travelMinutes: travel, point: x.point, alsoCounts: x.alsoCounts))
            if let b = x.point { before = b }
        }
        return r
    }

    private static func travelTime(_ a: MapPoint?, _ b: MapPoint?) -> Double {
        guard let a, let b else { return 1 }
        return a.meters(to: b) * 1.45 / 26 / 60
    }

    private static func twoOpt(_ l: [Candidate], _ from: MapPoint?) -> [Candidate] {
        var with = l.filter { $0.point != nil }, without = l.filter { $0.point == nil }
        guard with.count > 2 else { return with + without }
        func length(_ v: [Candidate]) -> Double {
            var t = from.map { $0.meters(to: v[0].point!) } ?? 0
            for (a, b) in zip(v, v.dropFirst()) { t += a.point!.meters(to: b.point!) }
            return t
        }
        var improves = true, best = length(with)
        while improves {
            improves = false
            for i in 0..<(with.count - 1) {
                for j in (i + 1)..<with.count {
                    var v = with
                    v[i...j].reverse()
                    let n = length(v)
                    if n < best - 1 { with = v; best = n; improves = true }
                }
            }
        }
        without.sort { $0.minutes < $1.minutes }
        return with + without
    }
}

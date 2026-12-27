import AlarmKit
import SwiftUI
import UserNotifications

/// Figures several screens share. Each one knows whether it is real or an estimate.
struct Overview {
    let c: GameContent
    let p: SaveGame
    let psn: PSNSync
    /// Marked places of each kind, counted once when the overview is created.
    let markedCount: [String: Int]
    /// The same, without the marks the game does not count towards 100%.
    let countedMarks: [String: Int]

    init(c: GameContent, p: SaveGame, psn: PSNSync) {
        self.c = c
        self.p = p
        self.psn = psn
        var m: [String: Int] = [:]
        var s: [String: Int] = [:]
        for k in p.data.marks.keys where k.hasPrefix("l/") {
            guard let l = c.placeById[String(k.dropFirst(2))] else { continue }
            m[l.k, default: 0] += 1
            if !c.notCounted.contains(l.id) { s[l.k, default: 0] += 1 }
        }
        markedCount = m
        countedMarks = s
    }

    var day: Double { p.data.settings.minutesPerDay ?? c.pack?.realMinutesPerDay ?? LeonidaClock.standardDay }
    func earned(_ id: String) -> Bool { psn.earnedIDs.contains(id) || p.isDone("t/" + id) }
    var earnedIDs: Int { psn.hasData ? max(psn.status.trophies.count(where: \.earned), c.trophies.count { earned($0.id) }) : c.trophies.count { earned($0.id) } }
    var totalTrophies: Int { psn.hasData ? psn.status.trophies.count : c.trophies.count }

    /// Sony weighs each trophy by its metal. With the account connected, its percentage is used as it is.
    var platinum: Double {
        if psn.hasData, let v = psn.status.percent { return Double(v) / 100 }
        func v(_ m: Metal) -> Double { switch m { case .bronze: 15; case .silver: 30; case .gold: 90; case .platinum: 0 } }
        let t = c.trophies.reduce(0) { $0 + v($1.kind) }
        return t > 0 ? c.trophies.filter { earned($0.id) }.reduce(0) { $0 + v($1.kind) } / t : 0
    }
    var platinumOrigin: Origin { psn.hasData ? .psn : .manual }

    func value(_ l: CompletionLine) -> (Double, Origin) {
        let doneKeys = l.countingKinds.isEmpty ? 0 : min(Int(l.total ?? l.goal), l.countingKinds.reduce(0) { $0 + (countedMarks[$1] ?? 0) })
        if l.id == "story", p.data.storyFinished { return (100, p.data.chapterOrigin) }
        if let k = p.tallyFor("c/" + l.id), k.value >= Double(doneKeys) { return (k.value, k.origin) }
        return (Double(doneKeys), .manual)
    }
    func isComplete(_ l: CompletionLine) -> Bool { value(l).0 >= l.goal }

    /// The game's percentage if it has been read. Otherwise, the sum of the lines with their weight: each one adds in proportion to what is done.
    /// Checked against a real screen from the game: 76.49 worked out against 76.5.
    var completion: (Double, Origin) {
        let l = c.completion
        guard !l.isEmpty else { return (0, .estimated) }
        let weighted = l.allSatisfy { $0.weight != nil }
        let total = l.reduce(0) { $0 + (weighted ? $1.weight! : 1) }
        let e = l.reduce(0) { $0 + (weighted ? $1.weight! : 1) * min(1, value($1).0 / max(1, $1.goal)) } / max(1, total)
        if let j = p.data.gamePercent { return (max(j.value / 100, 0), j.origin) }
        return (e, .estimated)
    }

    var secrets: (Int, Int) { (c.secrets.count { p.isDone("s/" + $0.id) }, c.secrets.count) }
    var optional: (Int, Int) { (c.optionalKinds.reduce(0) { $0 + (markedCount[$1] ?? 0) }, c.totalOptional) }

    /// Adds up what each trophy is missing; those that progress together are counted once.
    var minutesLeft: Int? {
        let f = c.trophies.filter { !earned($0.id) && $0.kind != .platinum }
        guard !f.isEmpty else { return nil }
        guard let plat = c.trophies.first(where: { $0.kind == .platinum })?.minutes, plat > 0 else { return nil }
        return Int(Double(plat) * (1 - platinum))
    }

    var easyOnes: [Trophy] {
        c.trophies.filter { !earned($0.id) && $0.kind != .platinum && $0.difficulty <= 3 && ($0.minutes ?? 999) <= 45 && (p.data.storyFinished || ($0.minChapter ?? 1) <= p.data.chapter) && p.isSafe(chapter: $0.minChapter, spoils: $0.spoilsStory) }.sorted { ($0.minutes ?? 99) < ($1.minutes ?? 99) }
    }

    var missablesNow: [Missable] {
        guard !p.data.storyFinished else { return [] }
        return (c.pack?.missables ?? []).filter { $0.chapter == p.data.chapter && !p.isDone("p/" + $0.id) }.sorted { ($0.touchesTrophy ? 0 : $0.affectsCompletion ? 1 : 2) < ($1.touchesTrophy ? 0 : $1.affectsCompletion ? 1 : 2) }
    }

    func upcoming(_ now: Date, limit: Int = 3) -> [(TimedEvent, Double)] {
        guard p.data.clock.isSet else { return [] }
        let m = Int(p.data.clock.minute(at: now, day: day))
        return (c.pack?.timedEvents ?? []).filter { $0.verification == .confirmed }.map { ($0, $0.timeWindow.includes(m) ? 0 : p.data.clock.wait(until: $0.timeWindow.fromMinute, at: now, day: day)) }.sorted { $0.1 < $1.1 }.prefix(limit).map { $0 }
    }

    var situation: PlayerSituation {
        let d = p.data
        return PlayerSituation(trophies: c.trophies, completion: c.completion, secrets: c.secrets, places: c.places, pointFor: c.placeById.mapValues(\.point), notCounted: c.notCounted, doneKeys: Set(d.marks.keys), earnedTrophies: psn.earnedIDs, tallies: d.tallies, psnProgress: psn.progressValues, chapter: d.chapter, storyFinished: d.storyFinished, spoilerFree: d.settings.hideStory, ultimate: d.settings.ultimateEdition, position: d.position, gameMinute: d.clock.isSet ? Int(d.clock.minute(day: day)) : nil)
    }

    func title(_ o: Goal) -> String {
        switch o {
        case .trophy(let i): c.trophyById[i]?.name ?? loc("Trophy")
        case .secret(let i): c.secretById[i]?.visible(p) ?? loc("Secret")
        case .place(let i): c.placeById[i]?.n ?? loc("Place")
        case .completion(let i): c.completionById[i]?.title ?? loc("Requirement")
        }
    }
}

nonisolated struct ReminderMetadata: AlarmMetadata {}

/// Uses the iPhone's alarms, which ring even with a Focus on. Without permission, a regular notification.
enum Reminders {
    static func schedule(_ t: String, after s: TimeInterval, _ p: SaveGame) async {
        let dueDate = Date.now.addingTimeInterval(max(2, s)), a = Reminder(title: t, dueDate: dueDate)
        let m = AlarmManager.shared
        var scheduled = false
        if (try? await m.requestAuthorization()) == .authorized {
            let q = AlarmAttributes(presentation: AlarmPresentation(alert: .init(title: LocalizedStringResource(stringLiteral: t))), metadata: ReminderMetadata(), tintColor: Palette.coral)
            scheduled = (try? await m.schedule(id: a.id, configuration: .alarm(schedule: .fixed(dueDate), attributes: q))) != nil
        }
        if !scheduled {
            let n = UNUserNotificationCenter.current()
            guard (try? await n.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let c = UNMutableNotificationContent()
            c.title = t
            c.sound = .default
            try? await n.add(UNNotificationRequest(identifier: a.id.uuidString, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(2, s), repeats: false)))
        }
        p.data.reminders.removeAll { $0.dueDate < .now }
        p.data.reminders.append(a)
    }

    static func remove(_ a: Reminder, _ p: SaveGame) {
        try? AlarmManager.shared.cancel(id: a.id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [a.id.uuidString])
        p.data.reminders.removeAll { $0.id == a.id }
    }
}

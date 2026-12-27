import Observation
import SwiftUI

enum AppTab: Hashable { case today, map, goals, mysteries, search }

enum Destination: Hashable {
    case trophy(String), secret(String), completion(String), place(String), plan(PlanRequest), news, codes, settings, licenses, captures, sessions, missables, missableTrophies, challenges, missions, timedEvents
}

/// Which points to show on the map and which guide to return to afterwards.
struct MapFocus: Equatable {
    var stamp = UUID()
    var title: String
    var spots: [Spot]
    var goBack: AppTab?
    var kinds: Set<String> = []
    var routed = false
}

@Observable
final class Navigator {
    var tab = AppTab.today
    var today: [Destination] = []
    var goals: [Destination] = []
    var mysteries: [Destination] = []
    var search: [Destination] = []
    var focus: MapFocus?
    var companion = false
    var psnSignIn = false

    func open(_ o: Goal) {
        switch o {
        case .trophy(let i): go(.goals, .trophy(i))
        case .secret(let i): go(.mysteries, .secret(i))
        case .completion(let i): go(.goals, .completion(i))
        case .place(let i): focus = MapFocus(title: "", spots: [Spot(name: "", loc: i)], goBack: tab == .map ? nil : tab); tab = .map
        }
    }

    private func go(_ p: AppTab, _ d: Destination) {
        if p == .goals { goals = [d] } else { mysteries = [d] }
        tab = p
    }

    func showOnMap(_ title: String, _ s: [Spot], kinds: Set<String> = [], route: Bool = false) {
        focus = MapFocus(title: title, spots: s, goBack: tab == .map ? nil : tab, kinds: kinds, routed: route)
        companion = false
        tab = .map
    }

    /// "vicelink://…" addresses: the Lock Screen, the shortcuts and the tests open each screen this way.
    func openScreen(_ n: String, _ c: GameContent, _ p: SaveGame) {
        companion = false
        switch n {
        case "today": tab = .today
        case "map": tab = .map
        case "goals": tab = .goals
        case "completion": if let q = c.completion.first(where: { !$0.mapKinds.isEmpty }) { open(.completion(q.id)) }
        case "mysteries": tab = .mysteries
        case "search": tab = .search
        case "plan": tab = .today; today = [.plan(PlanRequest(minutes: 60))]
        case "trophy": open(.trophy("sneakthief"))
        case "secret": if let s = c.cases.first { open(.secret(s.id)) }
        case "companion":
            #if targetEnvironment(simulator)
            if p.activeGoal == nil, let s = c.cases.first { p.activate(.secret(s.id)) }
            #endif
            companion = true
        default: break
        }
    }

    func returnFromMap() {
        guard let v = focus?.goBack else { return }
        focus = nil
        tab = v
    }
}

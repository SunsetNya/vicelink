import Foundation

/// The steps of a goal, as they are followed with the phone at your side.
enum Walkthrough {
    nonisolated struct Step: Hashable { var title: String?; var text: String; var help: String?; var spot: Spot?; var codes: [Code] = []; var timeWindow: TimeWindow?; var hidden = false; var stage: String?; var isPrerequisite = false }

    static func steps(_ o: Goal, _ content: GameContent, _ save: SaveGame) -> [Step] {
        switch o {
        case .trophy(let i):
            guard let t = content.trophyById[i] else { return [] }
            let before = t.prerequisites.map { Step(title: loc("You need first"), text: $0.text, help: $0.help, spot: $0.location, isPrerequisite: true) }
            return before + t.steps.map { Step(text: $0.text, help: $0.help, spot: $0.location, timeWindow: t.timeWindow) }
        case .secret(let i):
            guard let s = content.secretById[i] else { return [] }
            return (s.requirements.isEmpty ? [] : [Step(title: loc("Bring this"), text: s.requirements.joined(separator: "\n"))]) + s.stages.flatMap { e -> [Step] in
                let c = s.stages.count > 1 ? SaveGame.stageKey(s.id, e.id) : "s/" + s.id, n = save.isDone(c) ? 4 : save.level(c), t = s.stages.count > 1 ? e.title : nil
                if n >= 4 {
                    return e.steps.enumerated().map { k, x in Step(title: t, text: x, spot: k == 0 ? e.locations.first : nil, codes: k == e.steps.count - 1 ? e.codes : [], timeWindow: k == 0 ? e.timeWindow : nil, stage: c) }
                }
                return [Step(title: t, text: n >= 2 ? e.guidance : e.subtleHint, spot: n >= 3 ? e.locations.first : nil, timeWindow: e.timeWindow, hidden: true, stage: c)]
            }
        case .completion(let i):
            guard let q = content.completionById[i] else { return [] }
            return q.howTo.map { Step(text: $0) }
        case .place(let i):
            guard let l = content.placeById[i] else { return [] }
            return [Step(title: l.area, text: l.d ?? loc("Go to the point marked on the map."), spot: Spot(name: l.n, loc: l.id))]
        }
    }

    /// Moves forward or back and, on finishing a stage, marks it as done. Returns whether it moved.
    @discardableResult
    static func moveStep(_ d: Int, _ content: GameContent, _ save: SaveGame) -> Bool {
        guard let a = save.activeGoal else { return false }
        let p = steps(a.goal, content, save), i = min(a.step, max(0, p.count - 1)), n = i + d
        guard p.indices.contains(n) else { return false }
        if d > 0, let e = p[i].stage, p[n].stage != e, e.hasPrefix("e/") { save.setMark(e, true) }
        save.setStep(a.goal, n)
        return true
    }
}

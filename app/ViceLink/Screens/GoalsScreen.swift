import SwiftUI

struct GoalsScreen: View {
    enum GoalsTab: String, CaseIterable, Identifiable { case trophies = "Trophies", completion = "100%"; var id: String { rawValue } }
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @State private var goalsTab = GoalsTab.trophies
    @State private var status = Status.missing
    @State private var order = SortOrder.recommended
    @State private var group: String?
    @State private var onlyFavorites = false

    enum Status: String, CaseIterable, Identifiable { case missing = "Missing", earnedOnes = "Earned", all = "All"; var id: String { rawValue } }
    enum SortOrder: String, CaseIterable, Identifiable { case recommended = "Recommended", rarity = "Rarity", difficulty = "Difficulty", time = "Time", name = "Name", date = "Date"; var id: String { rawValue } }
    static var groups: [(String, String)] { [("story", loc("Story")), ("completion", loc("Activities and collecting")), ("characters", loc("Characters")), ("heists", loc("Robberies and money")), ("odd", loc("The odd ones"))] }

    private var r: Overview { .init(c: content, p: save, psn: psn) }

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: $nav.goals) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Picker(loc("Goal"), selection: $goalsTab) { ForEach(GoalsTab.allCases) { Text($0.shown).tag($0) } }.pickerStyle(.segmented)
                    if goalsTab == .trophies { trophies } else { CompletionView() }
                }
                .padding(20)
            }
            .backdrop()
            .navigationTitle(loc("Goals"))
            .toolbar {
                if goalsTab == .trophies {
                    if save.onPlayStation { ToolbarItem { Button(loc("Sync"), systemImage: "arrow.triangle.2.circlepath") { if psn.connected { Task { await psn.sync(content, save) } } else { nav.psnSignIn = true } }.symbolEffect(.rotate, isActive: psn.working) } }
                    ToolbarItem {
                        Menu(loc("Sort and filter"), systemImage: "line.3.horizontal.decrease") {
                            Picker(loc("Sort"), selection: $order) { ForEach(SortOrder.allCases) { Text($0.shown).tag($0) } }
                            Picker(loc("Group"), selection: $group) { Text(loc("All groups")).tag(String?.none); ForEach(Self.groups, id: \.0) { Text($0.1).tag(String?.some($0.0)) } }
                            Toggle(loc("Favorites only"), systemImage: "bookmark", isOn: $onlyFavorites)
                        }
                    }
                } else { ToolbarItem { Button(loc("Read a screenshot"), systemImage: "camera.viewfinder") { nav.goals.append(.captures) } } }
            }
            .destinations()
        }
    }

    private var list: [Trophy] {
        let l = content.trophies.filter { t in
            let g = r.earned(t.id)
            return (status == .all || (status == .earnedOnes) == g) && (group == nil || t.group == group) && (!onlyFavorites || save.data.favorites.contains("t/" + t.id))
        }
        switch order {
        case .recommended: return l.sorted { note($0) > note($1) }
        case .rarity: return l.sorted { (psn.trophy($0.id)?.rarity ?? 101) < (psn.trophy($1.id)?.rarity ?? 101) }
        case .difficulty: return l.sorted { $0.difficulty < $1.difficulty }
        case .time: return l.sorted { ($0.minutes ?? 9999) < ($1.minutes ?? 9999) }
        case .name: return l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .date: return l.sorted { (psn.trophy($0.id)?.date ?? .distantPast) > (psn.trophy($1.id)?.date ?? .distantPast) }
        }
    }

    /// First what can already be done, what is almost finished and what is quick.
    private func note(_ t: Trophy) -> Double {
        if t.kind == .platinum { return -99 }
        let can = save.data.storyFinished || (t.minChapter ?? 1) <= save.data.chapter
        let progressValue = t.counter.flatMap { k in psn.trophy(t.id)?.progressValue.map { $0 / max(1, k.goal) } } ?? 0
        return (can ? 50 : 0) + progressValue * 20 - Double(t.difficulty) * 2 - min(20, Double(t.minutes ?? 90) / 20)
    }

    private var trophies: some View {
        VStack(alignment: .leading, spacing: 22) {
            // Xbox achievements have no metals: one count says it all.
            if !save.onPlayStation { VStack(alignment: .leading, spacing: 4) { Text("\(r.earnedIDs)").font(.label(44, .black)).monospacedDigit(); Text(loc("of \(content.trophies.count)")).font(.subheadline).foregroundStyle(Palette.muted) } } else { HStack(spacing: 0) {
                ForEach(Metal.allCases, id: \.self) { m in
                    let t = content.trophies.filter { $0.kind == m }
                    VStack(spacing: 6) {
                        Image(systemName: "trophy.fill").font(.title2).foregroundStyle(m.gradient)
                        Text("\(t.count { r.earned($0.id) })").font(.label(22)).monospacedDigit()
                        Text(loc("of \(t.count)")).font(.caption).foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(loc("\(m.name): \(t.count { r.earned($0.id) }) of \(t.count)"))
                }
            } }
            if let f = psn.failure { Label(f, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Palette.gold) }
            if save.onPlayStation, psn.hasData { OriginTag(origin: .psn, date: psn.status.lastSync) } else if save.onPlayStation { Text(loc("Without PlayStation, you tick them yourself in each guide.")).font(.footnote).foregroundStyle(Palette.muted) }
            shortcut(loc("Trophies you can miss"), "hourglass", .missableTrophies).padding(.vertical, -10)
            Picker(loc("Status"), selection: $status) { ForEach(Status.allCases) { Text($0.shown).tag($0) } }.pickerStyle(.segmented)
            let l = list
            LazyVStack(spacing: 0) {
                ForEach(l) { t in
                    NavigationLink(value: Destination.trophy(t.id)) { TrophyRow(trophy: t) }.buttonStyle(.plain)
                    if t.id != l.last?.id { Divider().overlay(Palette.line).padding(.leading, 60) }
                }
            }
            .animation(.spring(duration: 0.4), value: l.map(\.id))
            if l.isEmpty { ContentUnavailableView(status == .missing ? loc("You're not missing any") : loc("None yet"), systemImage: "trophy") }
            VStack(spacing: 0) {
                shortcut(loc("What you can miss"), "hourglass", .missables)
                shortcut(loc("Missions and chapters"), "book.closed", .missions)
                shortcut(loc("Codes and combinations"), "lock.open", .codes)
            }
        }
    }

    private func shortcut(_ t: String, _ s: String, _ d: Destination) -> some View {
        NavigationLink(value: d) {
            HStack(spacing: 14) { Image(systemName: s).foregroundStyle(Palette.coral).frame(width: 28); Text(t).font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary) }.padding(.vertical, 14).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct TrophyRow: View {
    var trophy: Trophy
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn

    var body: some View {
        let s = psn.trophy(trophy.id), g = s?.earned == true || save.isDone("t/" + trophy.id), concealed = !g && !save.isSafe(chapter: trophy.minChapter, spoils: trophy.spoilsStory)
        HStack(spacing: 14) {
            TrophyBadge(metal: trophy.kind, icon: concealed ? nil : s?.icon ?? trophy.artwork, earned: g)
            VStack(alignment: .leading, spacing: 4) {
                Text(concealed ? loc("Story trophy") : trophy.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                HStack(spacing: 10) {
                    if g { Text(s?.date.map { $0.formatted(.dateTime.day().month().year().locale(AppContext.locale)) } ?? loc("Earned")).foregroundStyle(Palette.turquoise) } else {
                        if let m = trophy.minutes { Text(Format.minutes(m)) }
                        Text(loc("Difficulty \(trophy.difficulty)"))
                        if trophy.missable.status != "no" { Image(systemName: "hourglass").foregroundStyle(Palette.gold).accessibilityLabel(loc("Missable")) }
                    }
                    if let q = s?.rarity { Text("\(q, format: .number.precision(.fractionLength(1))) %") }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Palette.muted)
                if !g, let v = s?.progressValue, let m = s?.target, m > 1 { HStack(spacing: 8) { MeterBar(value: v / m, height: 4); Text("\(Int(v))/\(Int(m))").font(.caption2.monospacedDigit()).foregroundStyle(Palette.muted) } }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 11)
        .contentShape(.rect)
    }
}

struct TrophyDetail: View {
    var id: String
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @State private var view = false
    @State private var note = ""

    var body: some View {
        if let t = content.trophyById[id] { bodyText(t) } else { ContentUnavailableView(loc("This trophy could not be found"), systemImage: "trophy") }
    }

    private func bodyText(_ t: Trophy) -> some View {
        let s = psn.trophy(t.id), key = "t/" + t.id, g = s?.earned == true || save.isDone(key)
        let isSafe = g || view || save.isSafe(chapter: t.minChapter, spoils: t.spoilsStory)
        let level = g ? 4 : save.data.hints[key] ?? (t.hasHints ? save.data.settings.hintLevel : 4)
        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 18) {
                        TrophyBadge(metal: t.kind, icon: isSafe ? s?.icon ?? t.artwork : nil, earned: g, side: 88)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t.kind.label + (t.hidden ? loc(" (hidden)") : "")).font(.caption.weight(.semibold)).foregroundStyle(t.kind.gradient)
                            if let q = s?.rarity { Text(loc("\(q, format: .number.precision(.fractionLength(1)))% have it")).font(.datum) }
                            if g { Label(s?.date.map { $0.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(AppContext.locale)) } ?? loc("Earned"), systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(Palette.turquoise) }
                        }
                    }
                    Text(isSafe ? t.name : loc("Story trophy")).font(.label(29)).fixedSize(horizontal: false, vertical: true)
                    if isSafe { Text(s?.detail ?? t.officialDescription).italic().foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                }
                if isSafe {
                    if level >= 4 { Text(guide: t.whatToDo).font(.title3.weight(.medium)).fixedSize(horizontal: false, vertical: true) }
                    if let k = t.counter { progress(t, k, s) }
                    FlowLayout {
                        if let m = t.minutes { Fact(symbol: "hourglass", text: Format.minutes(m)) }
                        Fact(symbol: "gauge.with.dots.needle.50percent", text: loc("Difficulty \(t.difficulty) of 10"))
                        if let c = t.minChapter, c > 1 { Fact(symbol: "book.closed", text: loc("From chapter \(c)"), color: c > save.data.chapter ? Palette.gold : Palette.muted) }
                        if let p = Format.character(t.character) { Fact(symbol: "person", text: p) }
                        if let h = t.timeWindow { Fact(symbol: "clock", text: h.text) }
                        Fact(symbol: t.missable.status == "no" ? "checkmark.shield" : "hourglass", text: t.missable.status == "no" ? loc("Not missable") : t.missable.status == "yes" ? loc("Missable") : loc("Can go wrong"), color: t.missable.status == "no" ? Palette.muted : Palette.gold)
                    }
                    if level >= 4 || t.missable.status != "no", let d = t.missable.detail { Text(d).font(.subheadline).foregroundStyle(Palette.muted) }
                    buttonRow(t, key, g)
                    if t.hasHints, !g {
                        RevealView(level: level) { save.reveal(key, $0) } content: { n in
                            switch n {
                            case .hint: Text(guide: t.subtleHint).font(.title3)
                            case .guidance: Text(guide: t.guidance)
                            case .location: SpotsView(title: t.name, spots: t.locations, requirements: t.prerequisites.map(\.text))
                            case .solution: steps(t)
                            }
                        }
                    } else {
                        if !t.prerequisites.isEmpty { Block(title: loc("You need first"), symbol: "backpack") { ForEach(t.prerequisites, id: \.self) { detail($0, t) } } }
                        Block(title: loc("Step by step")) { steps(t) }
                        if !t.locations.isEmpty { Block(title: loc("Where")) { SpotsView(title: t.name, spots: t.locations) } }
                    }
                    if level >= 3, !t.mapKinds.isEmpty { Button(loc("Show every point on the map"), systemImage: "map") { nav.showOnMap(t.name, t.locations, kinds: Set(t.mapKinds)) }.font(.subheadline.weight(.semibold)).buttonStyle(.glass) }
                    if level >= 4 {
                        if let m = t.fastestMethod { Block(title: loc("The fastest way"), symbol: "bolt") { Text(guide: m) } }
                        if !t.conditions.isEmpty { Block(title: loc("Conditions"), symbol: "checklist") { BulletList(texts: t.conditions) } }
                        if !t.mistakes.isEmpty { Block(title: loc("Common mistakes"), symbol: "exclamationmark.triangle") { BulletList(texts: t.mistakes, symbol: "xmark", color: Palette.gold) } }
                        let fixes = t.ifItDoesNotUnlock.filter(Wording.applies)
                        if !fixes.isEmpty { Block(title: loc("If it doesn't unlock"), symbol: "wrench.and.screwdriver") { BulletList(texts: fixes) } }
                    }
                    let rel = t.related.compactMap { content.trophyById[$0] }
                    if !rel.isEmpty { Block(title: loc("Progress together")) { VStack(spacing: 0) { ForEach(rel) { x in NavigationLink(value: Destination.trophy(x.id)) { TrophyRow(trophy: x) }.buttonStyle(.plain) } } } }
                    TextField(loc("Your notes"), text: $note, axis: .vertical).lineLimit(1...6).padding(16).background(.white.opacity(0.07), in: .rect(cornerRadius: 18))
                        .onAppear { note = save.data.notes[key] ?? "" }
                        .onChange(of: note) { save.data.notes[key] = note.isEmpty ? nil : note }
                    SourcesView(sources: t.sources, doubts: t.doubts)
                } else { SpoilerNotice { view = true } }
            }
            .padding(20)
        }
        .backdrop()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem { Button(loc("Favorite"), systemImage: save.data.favorites.contains(key) ? "bookmark.fill" : "bookmark") { save.data.favorites.formSymmetricDifference([key]) } } }
    }

    private func progress(_ t: Trophy, _ k: Trophy.Counter, _ s: PSNTrophy?) -> some View {
        let c = save.tallyFor("t/" + t.id), v = s?.progressValue ?? c?.value ?? 0, m = s?.target ?? k.goal
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Format.number(v, money: k.unit.contains("$") || m >= 50_000)).font(.label(28)).monospacedDigit()
                Text(loc("of \(Format.number(m, money: k.unit.contains("$") || m >= 50_000)) \(k.unit)")).foregroundStyle(Palette.muted)
                Spacer()
                OriginTag(origin: s?.progressValue != nil ? .psn : c?.origin ?? .manual, date: s?.progressValue != nil ? psn.status.lastSync : c?.date)
            }
            MeterBar(value: v / max(1, m))
            if s?.progressValue == nil, m < 1000 { Stepper(loc("Adjust")) { save.tally("t/" + t.id, min(m, v + 1), total: m, origin: .manual) } onDecrement: { save.data.tallies["t/" + t.id] = Tally(value: max(0, v - 1), total: m, origin: .manual, date: .now) }.font(.footnote).foregroundStyle(Palette.muted) }
        }
    }

    private func buttonRow(_ t: Trophy, _ key: String, _ g: Bool) -> some View {
        HStack(spacing: 10) {
            if !g { Button { save.activate(.trophy(t.id)); save.openSession(); nav.companion = true } label: { Label(loc("Go for it"), systemImage: "gamecontroller.fill").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(Palette.coral) }
            if save.mark(key)?.origin != .psn, psn.trophy(t.id)?.earned != true { Button { withAnimation { save.toggle(key) } } label: { Label(g ? loc("Earned") : loc("I have it"), systemImage: g ? "checkmark.circle.fill" : "circle").frame(maxWidth: .infinity) }.buttonStyle(.glass) }
        }
        .controlSize(.large)
        .font(.subheadline.weight(.semibold))
    }

    private func steps(_ t: Trophy) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(t.steps.enumerated()), id: \.offset) { i, p in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(i + 1)").font(.label(19)).foregroundStyle(Palette.coral).frame(width: 30, alignment: .leading)
                    detail(p, t)
                }
            }
        }
    }

    private func detail(_ p: Trophy.Step, _ t: Trophy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(guide: p.text).fixedSize(horizontal: false, vertical: true)
            if let y = p.help { Text(guide: y).font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
            if let u = p.location { Button { nav.showOnMap(t.name, [u]) } label: { Label(u.name, systemImage: "mappin.and.ellipse").font(.footnote.weight(.semibold)).foregroundStyle(Palette.turquoise).multilineTextAlignment(.leading) }.buttonStyle(.plain) }
        }
    }
}

struct CompletionView: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav

    var body: some View {
        let r = Overview(c: content, p: save, psn: psn), c = r.completion, l = content.completion
        VStack(alignment: .leading, spacing: 26) {
            HStack(alignment: .lastTextBaseline) {
                TideNumber(value: c.0, text: "\(Int((c.0 * 100).rounded(.down)))%", size: 72, color: Palette.gold)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) { Text(loc("\(l.count { r.isComplete($0) }) of \(l.count)")).font(.label(19)); Text(loc("requirements done")).font(.caption).foregroundStyle(Palette.muted); OriginTag(origin: c.1, date: save.data.gamePercent?.date) }
            }
            Text(c.1 == .estimated ? loc("Worked out from what you've ticked. The game shows this screen when you finish the story: take a screenshot and the app will read the real numbers.") : loc("Read from the game's screen.")).font(.footnote).foregroundStyle(Palette.muted)
            Button(loc("Read my progress screen"), systemImage: "camera.viewfinder") { nav.goals.append(.captures) }.buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.large).font(.subheadline.weight(.semibold))
            ForEach([("story", loc("Story and jobs")), ("exploration", loc("Exploration and activities")), ("discovery", loc("Discovery"))], id: \.0) { g, t in
                let x = l.filter { $0.group == g }.sorted { $0.order < $1.order }
                if !x.isEmpty {
                    Block(title: t) {
                        VStack(spacing: 0) {
                            ForEach(x) { q in
                                let v = r.value(q), ok = v.0 >= q.goal
                                NavigationLink(value: Destination.completion(q.id)) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(alignment: .firstTextBaseline) {
                                            if ok { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.turquoise) }
                                            Text(q.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                                            Spacer(minLength: 12)
                                            Text("\(Format.number(v.0, money: q.isMoney)) / \(Format.number(q.goal, money: q.isMoney))").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(ok ? Palette.turquoise : Palette.muted)
                                        }
                                        MeterBar(value: v.0 / max(1, q.goal), color: ok ? Palette.turquoise : Palette.gold, height: 4)
                                    }
                                    .padding(.vertical, 12)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            NavigationLink(value: Destination.challenges) { Label(loc("The 80 challenges"), systemImage: "flag.checkered").font(.subheadline.weight(.semibold)) }.buttonStyle(.glass)
        }
    }
}

struct CompletionDetail: View {
    var id: String
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav

    var body: some View {
        if let q = content.completionById[id] {
            let r = Overview(c: content, p: save, psn: psn), v = r.value(q)
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(q.title).font(.label(26)).fixedSize(horizontal: false, vertical: true)
                        if q.title != q.name { Text(q.name).font(.subheadline).foregroundStyle(Palette.muted) }
                        HStack(alignment: .firstTextBaseline) { Text(Format.number(v.0, money: q.isMoney)).font(.label(36)).monospacedDigit(); Text(loc("of \(Format.number(q.goal, money: q.isMoney))")).foregroundStyle(Palette.muted); Spacer(); OriginTag(origin: v.1, date: save.tallyFor("c/" + q.id)?.date) }
                        MeterBar(value: v.0 / max(1, q.goal), color: Palette.gold)
                        Stepper(loc("Adjust by hand")) { save.tally("c/" + q.id, v.0 + step(q), total: q.total, origin: .manual) } onDecrement: { save.data.tallies["c/" + q.id] = Tally(value: max(0, v.0 - step(q)), total: q.total, origin: .manual, date: .now) }.font(.footnote).foregroundStyle(Palette.muted)
                    }
                    Text(guide: q.whatCounts).font(.title3.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    FlowLayout {
                        if let t = q.total, t != q.goal { Fact(symbol: "number", text: loc("There are \(Format.number(t)) in total")) }
                        if let d = q.unlocksAt?.chapter { Fact(symbol: "lock.open", text: loc("From chapter \(d)"), color: d > save.data.chapter ? Palette.gold : Palette.muted) }
                        if let m = q.minutes { Fact(symbol: "hourglass", text: Format.minutes(m)) }
                    }
                    if !q.mapKinds.isEmpty { Button(loc("Show the missing ones on the map"), systemImage: "map") { nav.showOnMap(q.title, [], kinds: Set(q.mapKinds)) }.buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.large).font(.subheadline.weight(.semibold)) }
                    if !q.howTo.isEmpty { Block(title: loc("How to do it")) { SolutionView(steps: q.howTo, codes: []) } }
                    if let c = q.tip { Block(title: loc("Tip"), symbol: "bolt") { Text(c) } }
                    if !q.mistakes.isEmpty { Block(title: loc("Watch out for this"), symbol: "exclamationmark.triangle") { BulletList(texts: q.mistakes, symbol: "xmark", color: Palette.gold) } }
                    Block(title: loc("Where the game shows it"), symbol: "gamecontroller") { Text(guide: q.whereShown) }
                    let t = q.trophies.compactMap { content.trophyById[$0] }
                    if !t.isEmpty { Block(title: loc("Also gives a trophy")) { ForEach(t) { x in NavigationLink(value: Destination.trophy(x.id)) { TrophyRow(trophy: x) }.buttonStyle(.plain) } } }
                    SourcesView(sources: q.sources, doubts: q.doubts + [q.weightNote].compactMap { $0 })
                }
                .padding(20)
            }
            .backdrop()
            .navigationBarTitleDisplayMode(.inline)
        } else { ContentUnavailableView(loc("This requirement could not be found"), systemImage: "chart.pie") }
    }
    private func step(_ q: CompletionLine) -> Double { q.isMoney ? 5000 : 1 }
}

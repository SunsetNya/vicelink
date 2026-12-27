import SwiftUI

struct MysteriesScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(Navigator.self) private var nav
    @State private var filter = Filter()
    @State private var showFilters = false
    @State private var surprise: Secret?

    struct Filter: Equatable {
        var status: Status = .pending
        var category: String?
        var region: String?
        var certainty: Certainty?
        var difficulty = 5
        var order: SortOrder = .interest
        var activeGoals: Int { [category != nil, region != nil, certainty != nil, difficulty < 5].count { $0 } }
    }
    enum Status: String, CaseIterable, Identifiable { case pending = "To do", started = "Started", discovered = "Discovered", all = "All"; var id: String { rawValue } }
    enum SortOrder: String, CaseIterable, Identifiable { case interest = "Interest", proximity = "Distance", difficulty = "Difficulty"; var id: String { rawValue } }

    private func passes(_ s: Secret) -> Bool {
        let h = save.isDone("s/" + s.id), e = save.stagesDone(s)
        switch filter.status {
        case .pending: if h { return false }
        case .started: if h || e == 0 { return false }
        case .discovered: if !h { return false }
        case .all: break
        }
        if let c = filter.category, s.category != c { return false }
        if let r = filter.region, s.region != r { return false }
        if let c = filter.certainty, s.verification != c { return false }
        return s.difficulty <= filter.difficulty
    }

    private func arrange(_ l: [Secret]) -> [Secret] {
        switch filter.order {
        case .interest: return l
        case .difficulty: return l.sorted { $0.difficulty < $1.difficulty }
        case .proximity:
            guard let me = save.data.position else { return l }
            func d(_ s: Secret) -> Double { s.spots.compactMap { content.point(for: $0)?.meters(to: me) }.min() ?? .infinity }
            return l.map { ($0, d($0)) }.sorted { $0.1 < $1.1 }.map(\.0)
        }
    }

    var body: some View {
        @Bindable var nav = nav
        let all = content.secrets, doneKeys = all.count { save.isDone("s/" + $0.id) }, l = all.filter(passes), cases = arrange(l.filter(\.isCase)), loose = arrange(l.filter { !$0.isCase })
        NavigationStack(path: $nav.mysteries) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack(alignment: .lastTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(doneKeys)").font(.label(64, .black)).monospacedDigit()
                            Text(loc("of \(all.count) secrets discovered")).font(.subheadline).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Button { surpriseMe() } label: { Label(loc("Surprise me"), systemImage: "wand.and.sparkles").font(.subheadline.weight(.semibold)).padding(.horizontal, 4) }.buttonStyle(.glassProminent).tint(Palette.coral)
                    }
                    Picker(loc("Status"), selection: $filter.status) { ForEach(Status.allCases) { Text($0.shown).tag($0) } }.pickerStyle(.segmented)
                    if !cases.isEmpty {
                        Block(title: loc("Cases")) { LazyVStack(spacing: 12) { ForEach(cases) { s in NavigationLink(value: Destination.secret(s.id)) { CaseCard(secret: s) }.buttonStyle(.plain) } } }
                    }
                    if !loose.isEmpty {
                        Block(title: loc("Single secrets")) { LazyVStack(spacing: 0) { ForEach(loose) { s in NavigationLink(value: Destination.secret(s.id)) { SecretRow(secret: s) }.buttonStyle(.plain); Divider().overlay(Palette.line) } } }
                    }
                    if l.isEmpty { ContentUnavailableView(loc("Nothing with these filters"), systemImage: "eye.slash", description: Text(loc("Remove one to see more secrets."))) }
                }
                .padding(20)
            }
            .backdrop()
            .navigationTitle(loc("Mysteries"))
            .toolbar {
                ToolbarItem { Button(loc("Timed events"), systemImage: "clock") { nav.mysteries.append(.timedEvents) } }
                ToolbarItem { Button(loc("Filter"), systemImage: filter.activeGoals > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease") { showFilters = true } }
            }
            .sheet(isPresented: $showFilters) { filterSheet.presentationDetents([.medium, .large]) }
            .sheet(item: $surprise) { s in NavigationStack { SecretDetail(id: s.id, surprise: true) } }
            .destinations()
        }
    }

    /// A confirmed one that can be done right now, ideally nearby and at the current in-game time.
    private func surpriseMe() {
        let m = save.data.clock.isSet ? Int(save.data.clock.minute(day: content.pack?.realMinutesPerDay ?? LeonidaClock.standardDay)) : nil
        let c = content.secrets.filter { !save.isDone("s/" + $0.id) && $0.verification == .confirmed && $0.status != "unsolved" && (save.data.storyFinished || ($0.minChapter ?? 1) <= save.data.chapter) && save.isSafe(chapter: $0.minChapter, spoils: $0.spoilsStory) }
        let p = c.map { s -> (Secret, Double) in
            var v = Double.random(in: 0...1) + (s.isCase ? 0.35 : 0)
            if let y = save.data.position, let d = s.spots.compactMap({ content.point(for: $0)?.meters(to: y) }).min() { v += max(0, 0.6 - d / 8000) }
            if let h = s.timeWindow, let m { v += h.includes(m) ? 0.6 : -0.3 }
            return (s, v)
        }
        surprise = p.max { $0.1 < $1.1 }?.0
    }

    private var filterSheet: some View {
        let cats = Dictionary(grouping: content.secrets, by: \.category).mapValues(\.count), regs = Dictionary(grouping: content.secrets.compactMap(\.region), by: { $0 }).mapValues(\.count)
        return NavigationStack {
            Form {
                Picker(loc("Sort by"), selection: $filter.order) { ForEach(SortOrder.allCases) { Text($0.shown).tag($0) } }
                if filter.order == .proximity, save.data.position == nil { Text(loc("First mark where you are: press and hold a point on the map.")).font(.footnote).foregroundStyle(.secondary) }
                Picker(loc("Category"), selection: $filter.category) { Text(loc("All")).tag(String?.none); ForEach(cats.keys.sorted(), id: \.self) { c in Text("\(Format.category(c).0) (\(cats[c] ?? 0))").tag(String?.some(c)) } }
                Picker(loc("Region"), selection: $filter.region) { Text(loc("All")).tag(String?.none); ForEach(regs.keys.sorted(), id: \.self) { r in Text("\(r) (\(regs[r] ?? 0))").tag(String?.some(r)) } }
                Picker(loc("Certainty"), selection: $filter.certainty) { Text(loc("Any")).tag(Certainty?.none); ForEach(Certainty.allCases, id: \.self) { Text($0.name).tag(Certainty?.some($0)) } }
                Stepper(loc("Difficulty up to \(filter.difficulty)"), value: $filter.difficulty, in: 1...5)
                if filter.activeGoals > 0 { Button(loc("Remove filters")) { let e = filter.status; filter = Filter(status: e) } }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(loc("Filter mysteries"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(loc("Done"), systemImage: "checkmark") { showFilters = false } } }
        }
    }
}

struct CaseCard: View {
    var secret: Secret
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save

    var body: some View {
        let h = save.isDone("s/" + secret.id), n = save.stagesDone(secret), p = secret.spots.compactMap { content.point(for: $0) }.first
        VStack(alignment: .leading, spacing: 0) {
            if let p { MiniMap(point: MapCentre.fuzzy(p, secret.id, save), zoom: 7.4, fuzzy: !h && save.level("s/" + secret.id) < 3).frame(height: 104).mask { LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) } }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(secret.label(save).0, systemImage: secret.label(save).1).foregroundStyle(Palette.coral)
                    Spacer()
                    Text(h ? loc("Discovered") : CaseStatus.name(secret.status)).foregroundStyle(h ? Palette.turquoise : Palette.muted)
                }
                .font(.caption.weight(.semibold))
                Text(secret.visible(save)).font(.system(.title3, weight: .bold).width(.expanded)).fixedSize(horizontal: false, vertical: true)
                Text(guide: secret.summary).font(.subheadline).foregroundStyle(Palette.muted).lineLimit(3)
                if secret.stages.count > 1 { HStack(spacing: 10) { MeterBar(value: Double(n) / Double(secret.stages.count), height: 4); Text(loc("\(n) of \(secret.stages.count)")).font(.caption.monospacedDigit()).foregroundStyle(Palette.muted) }.padding(.top, 2) }
            }
            .padding(18)
            .padding(.top, p == nil ? 0 : -22)
        }
        .background(Palette.panel, in: .rect(cornerRadius: 26, style: .continuous))
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect)
    }
}

enum MapCentre {
    /// With the secret covered, the header does not centre on the exact spot either.
    static func fuzzy(_ p: MapPoint, _ id: String, _ save: SaveGame) -> MapPoint { save.level("s/" + id) >= 3 || save.isDone("s/" + id) ? p : MapScreen.blur(p, id) }
}

enum CaseStatus {
    static func name(_ e: String) -> String {
        switch e {
        case "solved": loc("Solved by the community")
        case "partial": loc("Partly solved")
        default: loc("Unsolved")
        }
    }
}

extension Secret {
    /// "Aliens" or "Murders" already gives the subject away: until the guidance level it is only called a mystery.
    func label(_ p: SaveGame) -> (String, String) {
        let givesAway = ["aliens", "murders", "creature", "paranormal"].contains(category)
        return givesAway && !p.isDone("s/" + id) && p.level("s/" + id) < 2 ? (loc("Mystery"), "questionmark.circle") : Format.category(category)
    }
    func visible(_ p: SaveGame) -> String { p.isDone("s/" + id) || p.level("s/" + id) >= 4 ? name : safeName }
}

struct SecretRow: View {
    var secret: Secret
    @Environment(SaveGame.self) private var save
    var body: some View {
        let h = save.isDone("s/" + secret.id)
        HStack(spacing: 14) {
            Image(systemName: h ? "checkmark" : secret.label(save).1).font(.system(size: 17, weight: .semibold)).foregroundStyle(h ? Palette.turquoise : Palette.coral).frame(width: 40, height: 40).background(.white.opacity(0.07), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(secret.visible(save)).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Text([secret.region, secret.timeWindow?.text].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            if secret.verification != .confirmed { Image(systemName: secret.verification.symbol).font(.caption).foregroundStyle(secret.verification.color).accessibilityLabel(secret.verification.name) }
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 11)
        .contentShape(.rect)
    }
}

struct SecretDetail: View {
    var id: String
    var surprise = false
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var close
    @State private var note = ""

    var body: some View {
        if let s = content.secretById[id] { bodyText(s) } else { ContentUnavailableView(loc("This secret is no longer on the list"), systemImage: "eye.slash") }
    }

    private func bodyText(_ s: Secret) -> some View {
        let key = "s/" + s.id, h = save.isDone(key), level = h ? 4 : save.level(key), p = s.spots.compactMap { content.point(for: $0) }.first
        return ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if let p { MiniMap(point: MapCentre.fuzzy(p, s.id, save), zoom: level >= 3 ? 9 : 7.6, pin: level >= 3 ? "easter-egg" : nil, fuzzy: level < 3).frame(height: 190).clipShape(.rect(cornerRadius: 26, style: .continuous)) }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) { Label(s.label(save).0, systemImage: s.label(save).1).font(.caption.weight(.semibold)).foregroundStyle(Palette.coral); if s.singleSource { Label(loc("Only on the map, with a picture"), systemImage: "camera.viewfinder").font(.caption.weight(.semibold)).foregroundStyle(Palette.gold) } else { CertaintyTag(certainty: s.verification) } }
                    Text(s.visible(save)).font(.label(28)).fixedSize(horizontal: false, vertical: true)
                    Text(guide: s.summary).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    FlowLayout {
                        if s.isCase { Fact(symbol: "folder", text: CaseStatus.name(s.status)) }
                        if let r = level >= 2 ? s.area ?? s.region : s.region { Fact(symbol: "map", text: r) }
                        if let m = s.minutes { Fact(symbol: "hourglass", text: Format.minutes(m)) }
                        Fact(symbol: "gauge.with.dots.needle.50percent", text: loc("Difficulty \(s.difficulty) of 5"))
                        if let c = s.minChapter, c > 1 { Fact(symbol: "book.closed", text: loc("From chapter \(c)"), color: c > save.data.chapter ? Palette.gold : Palette.muted) }
                        if let j = Format.character(s.character) { Fact(symbol: "person", text: j) }
                        if let c = s.weather { Fact(symbol: "cloud.fog", text: c) }
                        if let m = save.mark(key) { OriginTag(origin: m.origin, date: m.date).padding(.vertical, 7) }
                    }
                }
                if let hr = s.timeWindow { TimeWindowCountdown(timeWindow: hr) }
                if save.isSafe(chapter: s.minChapter, spoils: s.spoilsStory) || save.data.hints[key] != nil { help(s, level) } else {
                    SpoilerNotice { save.reveal(key, 1) }
                }
                actions(s, h)
                if level >= 4 { extra(s) }
                if !s.trophies.isEmpty { Block(title: loc("Helps with these trophies")) { ForEach(s.trophies.compactMap { content.trophyById[$0] }) { t in Button { closeIf(); nav.open(.trophy(t.id)) } label: { TrophyRow(trophy: t) }.buttonStyle(.plain) } } }
                let rel = s.related.compactMap { content.secretById[$0] }
                if !rel.isEmpty { Block(title: loc("Connected clues")) { ForEach(rel) { r in NavigationLink { SecretDetail(id: r.id) } label: { SecretRow(secret: r) }.buttonStyle(.plain) } } }
                TextField(loc("Your investigation notes"), text: $note, axis: .vertical).lineLimit(2...8).padding(16).background(.white.opacity(0.07), in: .rect(cornerRadius: 18))
                    .onAppear { note = save.data.notes[key] ?? "" }
                    .onChange(of: note) { save.data.notes[key] = note.isEmpty ? nil : note }
                SourcesView(sources: s.sources, doubts: level >= 4 ? s.doubts : [])
            }
            .padding(20)
        }
        .backdrop()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if surprise { ToolbarItem(placement: .cancellationAction) { Button(loc("Close"), systemImage: "xmark") { close() } } }
            ToolbarItem { Button(loc("Save"), systemImage: save.data.favorites.contains(key) ? "bookmark.fill" : "bookmark") { save.data.favorites.formSymmetricDifference([key]) } }
        }
    }

    private func closeIf() { if surprise { close() } }

    @ViewBuilder private func help(_ s: Secret, _ level: Int) -> some View {
        if s.stages.count > 1 {
            Block(title: loc("The investigation"), symbol: "point.3.connected.trianglepath.dotted") {
                VStack(spacing: 12) { ForEach(Array(s.stages.enumerated()), id: \.element.id) { i, e in StageCard(secret: s, stage: e, number: i + 1, isOpen: i == save.stagesDone(s)) } }
            }
        } else {
            RevealView(level: level) { save.reveal("s/" + s.id, $0) } content: { n in
                switch n {
                case .hint: Text(guide: s.subtleHint).font(.title3).fixedSize(horizontal: false, vertical: true)
                case .guidance: Text(guide: s.guidance).fixedSize(horizontal: false, vertical: true)
                case .location: SpotsView(title: s.visible(save), spots: s.spots, requirements: s.requirements)
                case .solution: SolutionView(steps: s.stages.flatMap(\.steps), codes: s.stages.flatMap(\.codes), outcome: s.whatHappens ?? s.stages.first?.whatHappens)
                }
            }
        }
    }

    private func actions(_ s: Secret, _ h: Bool) -> some View {
        HStack(spacing: 10) {
            Button { withAnimation(.spring) { save.markSecret(s, !h) } } label: { Label(h ? loc("Discovered") : loc("I've discovered it"), systemImage: h ? "checkmark.circle.fill" : "eye").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent).tint(h ? Palette.turquoise.mix(with: .black, by: 0.35) : Palette.coral)
                .sensoryFeedback(.success, trigger: h) { _, n in n }
            if !h { Button { save.activate(.secret(s.id)); save.openSession(); closeIf(); nav.companion = true } label: { Label(loc("Follow it"), systemImage: "gamecontroller").frame(maxWidth: .infinity) }.buttonStyle(.glass) }
        }
        .controlSize(.large)
        .font(.subheadline.weight(.semibold))
    }

    @ViewBuilder private func extra(_ s: Secret) -> some View {
        if s.stages.count > 1, let q = s.whatHappens { Block(title: loc("What happens")) { Text(guide: q) } }
        if let d = s.after { Block(title: loc("And after that")) { Text(guide: d) } }
        if let r = s.reward { Block(title: loc("Reward"), symbol: "gift") { Text(guide: r) } }
        if let t = s.meaning { Block(title: loc("The story behind it")) { Text(guide: t) } }
        if !s.theories.isEmpty { Block(title: loc("Community theories"), symbol: "lightbulb") { BulletList(texts: s.theories, symbol: "lightbulb", color: Palette.lilac) } }
        if !s.openQuestions.isEmpty { Block(title: loc("Nobody knows yet"), symbol: "questionmark.circle") { BulletList(texts: s.openQuestions, symbol: "questionmark", color: Palette.gold) } }
        if !s.debunked.isEmpty { Block(title: loc("Tested and false"), symbol: "xmark.seal") { BulletList(texts: s.debunked, symbol: "xmark", color: Palette.muted) } }
    }
}

private struct StageCard: View {
    var secret: Secret
    var stage: Stage
    var number: Int
    var isOpen: Bool
    @Environment(SaveGame.self) private var save
    @State private var view: Bool?

    var body: some View {
        let c = SaveGame.stageKey(secret.id, stage.id), h = save.isDone(c), on = view ?? (isOpen && !h)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Button { withAnimation(.spring) { save.toggleStage(secret, stage) } } label: {
                    Image(systemName: h ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(h ? Palette.turquoise : Palette.muted).frame(width: 34, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(h ? loc("Stage done") : loc("Mark stage as done"))
                .sensoryFeedback(.success, trigger: h) { _, n in n }
                Button { withAnimation(.spring(duration: 0.4)) { view = !on } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(stage.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                            if stage.verification != .confirmed { CertaintyTag(certainty: stage.verification) }
                        }
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.secondary).rotationEffect(.degrees(on ? 180 : 0))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if on {
                if let hr = stage.timeWindow { TimeWindowCountdown(timeWindow: hr) }
                RevealView(level: h ? 4 : save.level(c)) { save.reveal(c, $0) } content: { n in
                    switch n {
                    case .hint: Text(guide: stage.subtleHint).font(.title3).fixedSize(horizontal: false, vertical: true)
                    case .guidance: Text(guide: stage.guidance).fixedSize(horizontal: false, vertical: true)
                    case .location: SpotsView(title: stage.title, spots: stage.locations, requirements: number == 1 ? secret.requirements : [])
                    case .solution: SolutionView(steps: stage.steps, codes: stage.codes, outcome: stage.whatHappens)
                    }
                }
            }
        }
        .padding(16)
        .background(Palette.panel, in: .rect(cornerRadius: 22, style: .continuous))
    }
}

struct SpotsView: View {
    var title: String
    var spots: [Spot]
    var requirements: [String] = []
    @Environment(Navigator.self) private var nav
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !requirements.isEmpty { BulletList(texts: requirements, symbol: "backpack", color: Palette.gold) }
            if spots.isEmpty { Text(loc("Nobody has published an exact spot.")).foregroundStyle(.secondary) }
            ForEach(spots, id: \.self) { s in SpotRow(spot: s) { nav.showOnMap(title, [s]) } }
            if spots.count > 1 { Button(loc("Show all \(spots.count) on the map"), systemImage: "map") { nav.showOnMap(title, spots) }.font(.subheadline.weight(.semibold)).buttonStyle(.glass) }
        }
    }
}

struct SolutionView: View {
    var steps: [String]
    var codes: [Code]
    var outcome: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(i + 1)").font(.label(17)).foregroundStyle(Palette.coral).frame(width: 26, alignment: .leading)
                    Text(guide: t).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !codes.isEmpty { LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 10) { ForEach(codes, id: \.self) { CodeBadge(code: $0) } } }
            if let s = outcome { Label { Text(guide: s) } icon: { Image(systemName: "sparkles").foregroundStyle(Palette.gold) }.fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct SpoilerNotice: View {
    var onView: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(loc("This contains parts of the story you haven't played"), systemImage: "eye.slash").font(.headline)
            Text(loc("It is covered according to the chapter you're on.")).foregroundStyle(Palette.muted)
            Button(loc("Show it anyway")) { withAnimation { onView() } }.buttonStyle(.glass)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel, in: .rect(cornerRadius: 22, style: .continuous))
    }
}

/// How long is left, in real minutes, until that in-game time.
struct TimeWindowCountdown: View {
    var timeWindow: TimeWindow
    @Environment(SaveGame.self) private var save
    @Environment(GameContent.self) private var content
    @State private var setting = false
    var body: some View {
        let day = save.data.settings.minutesPerDay ?? content.pack?.realMinutesPerDay ?? LeonidaClock.standardDay
        TimelineView(.periodic(from: .now, by: 5)) { t in
            let r = save.data.clock, m = Int(r.minute(at: t.date, day: day)), already = r.isSet && timeWindow.includes(m)
            HStack(spacing: 14) {
                Image(systemName: already ? "clock.badge.checkmark" : "clock").font(.title3).foregroundStyle(already ? Palette.turquoise : Palette.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc("From \(timeWindow.from) to \(timeWindow.until), in-game time")).font(.subheadline.weight(.semibold))
                    Text(!r.isSet ? loc("Set the in-game time and I'll tell you how long is left") : already ? loc("It's now") : missing(r.margin(until: timeWindow.fromMinute, at: t.date, day: day))).font(.footnote).foregroundStyle(Palette.muted)
                    if r.isSet, !already, let s = r.nap(until: timeWindow.fromMinute, at: t.date, day: day) { Text(loc("Sleep until \(LeonidaClock.pattern(s.bed)) and it will be \(duration(s.wait))")).font(.footnote).foregroundStyle(Palette.gold) }
                }
                Spacer(minLength: 0)
                if !r.isSet { Button(loc("Set time")) { setting = true }.font(.footnote.weight(.semibold)).buttonStyle(.glass) } else if !already {
                    Button(loc("Remind me"), systemImage: "bell") { Task { let m = r.margin(until: timeWindow.fromMinute, day: day); await Reminders.schedule(m.long - m.short > 90 ? loc("Get going: it will soon be \(timeWindow.from) in Leonida") : loc("It's \(timeWindow.from) in Leonida"), after: m.short, save) } }.labelStyle(.iconOnly).buttonStyle(.glass)
                }
            }
        }
        .padding(14)
        .background(.white.opacity(0.07), in: .rect(cornerRadius: 18))
        .sheet(isPresented: $setting) { SetClockSheet().presentationDetents([.height(330)]) }
    }
    /// At night the in-game clock runs faster and nobody has measured by how much: the margin is stated, and the reminder rings at the short end.
    private func missing(_ m: (short: TimeInterval, long: TimeInterval)) -> String {
        let a = Int((m.short / 60).rounded(.down)), b = Int((m.long / 60).rounded(.up))
        return m.long - m.short > 90 ? loc("Between \(a) and \(b) real minutes left") : loc("About \(duration(m.long)) real left")
    }
    private func duration(_ s: Double) -> String { s < 90 ? loc("\(Int(s)) seconds") : loc("\(Int((s / 60).rounded())) minutes") }
}

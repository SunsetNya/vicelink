import SwiftUI
import Translation

extension View {
    func backdrop() -> some View { background(Palette.backdrop.ignoresSafeArea()) }

    func destinations() -> some View {
        navigationDestination(for: Destination.self) { d in
            switch d {
            case .trophy(let i): TrophyDetail(id: i)
            case .secret(let i): SecretDetail(id: i)
            case .completion(let i): CompletionDetail(id: i)
            case .place: EmptyView()
            case .plan(let p): PlanScreen(request: p)
            case .news: NewsScreen()
            case .codes: CodesScreen()
            case .settings: SettingsScreen()
            case .licenses: LicensesScreen()
            case .captures: ScreenshotsScreen()
            case .sessions: SessionsScreen()
            case .missables: MissablesScreen()
            case .missableTrophies: MissablesScreen(trophiesOnly: true)
            case .challenges: ChallengesScreen()
            case .missions: MissionsScreen()
            case .timedEvents: TimedEventsScreen()
            }
        }
    }
}

struct NewsScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(NewsFeed.self) private var news
    @State private var translated: [String: (String, String)] = [:]
    @State private var languagePair: TranslationSession.Configuration?
    /// Whether the iPhone already has English and Spanish. Without them, any attempt to translate opens Apple's download sheet.
    @State private var language = LanguageAvailability.Status.unsupported
    @State private var waiting = false
    @State private var revealed: Set<String> = []

    var body: some View {
        let l = news.latest(content)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                HStack {
                    if let m = news.message { Text(m).font(.footnote).foregroundStyle(Palette.muted) } else if let u = news.last { Text(loc("Checked \(u.formatted(.relative(presentation: .named).locale(AppContext.locale)))")).font(.footnote).foregroundStyle(Palette.muted) }
                    Spacer()
                    Button(loc("Check"), systemImage: "arrow.clockwise") { Task { await news.refresh(content) } }.buttonStyle(.glass).disabled(news.working)
                }
                if AppContext.language == .spanish, language == .supported, l.contains(where: { $0.kind == "community" && translated[$0.id] == nil }) {
                    VStack(alignment: .leading, spacing: 8) {
                        Button { translate() } label: { Label(waiting ? loc("Waiting for the language…") : loc("Translate what is in English"), systemImage: "translate") }.font(.subheadline.weight(.semibold)).buttonStyle(.glass).disabled(waiting)
                        Text(loc("The first time, your iPhone has to download English and Spanish. After that it translates on its own.")).font(.caption).foregroundStyle(Palette.muted)
                    }
                }
                ForEach(l) { n in
                    let concealed = save.data.settings.hideStory && n.spoilsStory && !save.data.storyFinished && !revealed.contains(n.id)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text(Self.kind(n.kind)).foregroundStyle(Palette.coral); Text(NewsFeed.day(n.date)?.formatted(.dateTime.day().month(.wide).locale(AppContext.locale)) ?? n.date).foregroundStyle(Palette.muted) }.font(.caption.weight(.semibold))
                        if concealed {
                            Text(loc("It may reveal parts of the story or of a mystery.")).foregroundStyle(Palette.muted)
                            Button(loc("Read it")) { withAnimation { _ = revealed.insert(n.id) } }.font(.subheadline.weight(.semibold)).buttonStyle(.glass)
                        } else {
                            Text(translated[n.id]?.0 ?? n.title).font(.headline)
                            Text(translated[n.id]?.1 ?? n.text).font(.subheadline).foregroundStyle(Palette.muted)
                            if n.kind == "community", AppContext.language == .spanish { Text(translated[n.id] == nil ? loc("Original in English") : loc("Translated on your iPhone")).font(.caption2).foregroundStyle(.tertiary) }
                            ForEach(n.sources, id: \.self) { f in if let u = URL(string: f.url) { Link(f.title, destination: u).font(.caption) } }
                        }
                    }
                }
                if l.isEmpty { ContentUnavailableView(loc("No news yet"), systemImage: "newspaper") }
            }
            .padding(20)
        }
        .backdrop()
        .navigationTitle(loc("News"))
        .translationTask(languagePair) { s in
            // The download is requested only once, and only if the button was pressed. Without the language nothing is translated: every attempt would open another sheet.
            if language != .installed {
                waiting = true
                defer { waiting = false }
                do { try await s.prepareTranslation() } catch { return }
                for _ in 0..<60 {
                    language = await Self.availability()
                    if language == .installed || Task.isCancelled { break }
                    try? await Task.sleep(for: .seconds(2))
                }
                guard language == .installed else { return }
            }
            let q = news.community.filter { translated[$0.id] == nil }
            for n in q { if let t = try? await s.translate(n.title), let c = try? await s.translate(n.text) { translated[n.id] = (t.targetText, c.targetText) } }
        }
        .onAppear { save.data.newsSeen = .now }
        .task(id: news.community.map(\.id)) {
            guard AppContext.language == .spanish else { return }
            language = await Self.availability()
            if language == .installed { translate() }
        }
    }

    private static let english = Locale.Language(identifier: "en"), spanish = Locale.Language(identifier: "es")
    private static func availability() async -> LanguageAvailability.Status { await LanguageAvailability().status(from: english, to: spanish) }
    private func translate() { if languagePair == nil { languagePair = .init(source: Self.english, target: Self.spanish) } else { languagePair?.invalidate() } }

    private static func kind(_ t: String) -> String {
        switch t {
        case "patch": loc("Official patch")
        case "solved": loc("Mystery solved")
        case "guide": loc("Guide")
        case "notice": loc("Notice")
        case "community": loc("The community")
        default: loc("Discovery")
        }
    }
}

struct CodesScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(Navigator.self) private var nav
    @State private var text = ""
    @State private var seenList: Set<String> = []
    @State private var cheats = false

    var body: some View {
        List {
            Picker(loc("What to show"), selection: $cheats) { Text(loc("Safes and doors")).tag(false); Text(loc("Cheats")).tag(true) }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowSeparator(.hidden)
            if cheats { cheatList } else { codeList }
        }
        .listStyle(.plain)
        .searchable(text: $text, prompt: cheats ? loc("Money, vehicle, weather…") : loc("Safe, door, neighborhood…"))
        .backdrop()
        .navigationTitle(cheats ? loc("Cheats") : loc("Codes"))
    }

    private func matchesQuery(_ t: [String?]) -> Bool { text.isEmpty || SearchEngine.normalize(t.compactMap { $0 }.joined(separator: " ")).contains(SearchEngine.normalize(text)) }

    private var codeList: some View {
        ForEach((content.pack?.codes ?? []).filter { matchesQuery([$0.what, $0.region, $0.place]) }) { c in
            let v = seenList.contains(c.id)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(v ? c.what : c.safeWhat).font(.subheadline.weight(.semibold))
                        if let r = c.region { Text(r).font(.caption).foregroundStyle(Palette.muted) }
                    }
                    Spacer()
                    if !v { Button(loc("Show")) { withAnimation { _ = seenList.insert(c.id) } }.font(.subheadline.weight(.bold)).foregroundStyle(Palette.coral).buttonStyle(.plain) } else if let k = c.value { Text(k).font(.system(.title2, design: .monospaced, weight: .heavy)).foregroundStyle(Palette.gold).textSelection(.enabled) } else { Text(loc("Changes")).font(.subheadline.weight(.bold)).foregroundStyle(Palette.gold) }
                    if v, c.loc != nil || c.point != nil { Button(loc("Map"), systemImage: "map") { nav.showOnMap(c.what, [Spot(name: c.what, loc: c.loc, point: c.point)]) }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.turquoise) }
                }
                if v {
                    if let l = c.place { Text(guide: l).font(.footnote) }
                    if let d = c.whereTheClueIs { Label(d, systemImage: "eye").font(.footnote).foregroundStyle(Palette.muted) }
                    if let n = c.note { Text(guide: n).font(.footnote).foregroundStyle(Palette.muted) }
                    if !c.possible.isEmpty { Label(loc("It is one of these: \(c.possible.joined(separator: ", "))"), systemImage: "list.number").font(.footnote.monospacedDigit()) }
                    if !c.seenList.isEmpty { Label(loc("Other players have seen: \(c.seenList.joined(separator: ", "))"), systemImage: "person.2").font(.footnote.monospacedDigit()).foregroundStyle(Palette.muted) }
                    if c.verification != "confirmed" { Text(c.verification == "disputed" ? loc("Guides disagree") : loc("Only one source says so")).font(.caption).foregroundStyle(Palette.gold) }
                }
            }
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private var cheatList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(loc("They turn off trophies and saving"), systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(Palette.gold)
            Text(loc("From the first cheat on, no trophy unlocks and you can't save until you load an earlier game. They only exist once the story is finished. Save in a separate slot first.")).font(.subheadline).foregroundStyle(Palette.muted)
            Text(loc("Take out the phone, hold L1 and R1 and enter the sequence on the D-pad.")).font(.subheadline)
        }
        .listRowBackground(Color.clear)
        ForEach((content.pack?.cheats ?? []).filter { matchesQuery([$0.name, $0.effect]) }) { t in
            VStack(alignment: .leading, spacing: 5) {
                Text(t.name).font(.subheadline.weight(.semibold))
                Text(t.arrows).font(.system(.title3, design: .monospaced, weight: .bold)).foregroundStyle(Palette.gold)
                Text(guide: t.effect).font(.footnote).foregroundStyle(Palette.muted)
                if let d = t.howToUnlock { Label(d, systemImage: "lock.open").font(.caption).foregroundStyle(Palette.muted) }
            }
            .listRowBackground(Color.clear)
        }
    }
}

struct TimedEventsScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @State private var setting = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { t in
            let r = Overview(c: content, p: save, psn: psn), clock = save.data.clock, m = Int(clock.minute(at: t.date, day: r.day))
            let l = (content.pack?.timedEvents ?? []).map { ($0, $0.timeWindow.includes(m) && clock.isSet) }.sorted { a, b in a.1 != b.1 ? a.1 : (a.0.timeWindow.fromMinute - m + 1440) % 1440 < (b.0.timeWindow.fromMinute - m + 1440) % 1440 }
            List {
                Button { setting = true } label: { HStack { Text(clock.isSet ? LeonidaClock.pattern(m) : "--:--").font(.label(44)).monospacedDigit(); Spacer(); Text(clock.isSet ? loc("Adjust") : loc("Set the time")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.coral) } }.buttonStyle(.plain).listRowBackground(Color.clear)
                ForEach(l, id: \.0.id) { e, already in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading) { Text(e.from).font(.label(16)); Text(e.until).font(.caption).foregroundStyle(Palette.muted) }.monospacedDigit().foregroundStyle(already ? Palette.turquoise : .white).frame(width: 70, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(save.data.settings.hintLevel >= 4 ? e.name : e.safeName).font(.subheadline.weight(.semibold))
                            Text(already ? loc("It's now") : clock.isSet ? loc("\(Int(clock.wait(until: e.timeWindow.fromMinute, at: t.date, day: r.day) / 60)) real min left") : e.weather ?? "").font(.caption).foregroundStyle(already ? Palette.turquoise : Palette.muted)
                            if e.verification != .confirmed { CertaintyTag(certainty: e.verification) }
                        }
                        Spacer(minLength: 0)
                        if e.loc != nil || e.point != nil { Button(loc("Map"), systemImage: "map") { nav.showOnMap(e.safeName, [Spot(name: e.safeName, loc: e.loc, point: e.point)]) }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.turquoise) }
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
        }
        .backdrop()
        .navigationTitle(loc("Depending on the time"))
        .sheet(isPresented: $setting) { SetClockSheet().presentationDetents([.height(330)]) }
    }
}

struct MissablesScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @State var trophiesOnly = false
    var body: some View {
        let g = Dictionary(grouping: (content.pack?.missables ?? []).filter { !trophiesOnly || $0.touchesTrophy }, by: { $0.chapter ?? 0 })
        List {
            VStack(alignment: .leading, spacing: 12) {
                Picker(loc("What to show"), selection: $trophiesOnly) { Text(loc("Everything")).tag(false); Text(loc("Trophies only")).tag(true) }.pickerStyle(.segmented)
                if trophiesOnly { Text(loc("No trophy expires for good, according to the guides we checked. These can be spoiled if something goes wrong, and the platinum with them.")).font(.footnote).foregroundStyle(Palette.muted) }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            ForEach(g.keys.sorted(), id: \.self) { c in
                Section(c == 0 ? loc("At any time") : loc("Chapter \(c)")) {
                    ForEach(g[c] ?? []) { x in
                        let h = save.isDone("p/" + x.id), concealed = save.data.settings.hideStory && c > save.data.chapter && !save.data.storyFinished
                        HStack(alignment: .top, spacing: 14) {
                            Button { save.toggle("p/" + x.id) } label: { Image(systemName: h ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(h ? Palette.turquoise : Palette.muted) }.buttonStyle(.plain).accessibilityLabel(h ? loc("Done") : loc("Mark as done"))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(concealed ? x.safeName : x.name).font(.subheadline.weight(.semibold))
                                if !concealed { Text(guide: x.whatToDo).font(.subheadline).foregroundStyle(Palette.muted); Label(x.limit, systemImage: "hourglass").font(.caption).foregroundStyle(Palette.gold); if let r = x.caveat { Label(([r] + x.doubts.prefix(1)).joined(separator: ". "), systemImage: "questionmark.circle").font(.caption).foregroundStyle(Palette.muted) } }
                                Text(x.effect).font(.caption).foregroundStyle(x.touchesTrophy ? Palette.coral : Palette.muted)
                                if !concealed { ForEach((x.trophies ?? []).compactMap { content.trophyById[$0] }) { t in Label(t.name, systemImage: "trophy.fill").font(.caption.weight(.semibold)).foregroundStyle(t.kind.gradient) } }
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.05))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .backdrop()
        .navigationTitle(loc("Missable"))
    }
}

struct ChallengesScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    var body: some View {
        let l = content.pack?.challenges ?? [], g = Dictionary(grouping: l, by: \.group)
        List {
            Text(loc("\(l.count { save.isDone("d/" + $0.id) }) of \(l.count)")).font(.label(30)).listRowBackground(Color.clear)
            ForEach(g.keys.sorted(), id: \.self) { k in
                Section(k) {
                    ForEach(g[k] ?? []) { x in
                        let h = save.isDone("d/" + x.id)
                        Button { save.toggle("d/" + x.id); save.tally("t/one-last-thing", Double(l.count { save.isDone("d/" + $0.id) }), total: 50, origin: .manual); save.tally("c/" + (content.completion.first { $0.trophies.contains("one-last-thing") }?.id ?? "challenges"), Double(l.count { save.isDone("d/" + $0.id) }), origin: .manual) } label: {
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: h ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(h ? Palette.turquoise : Palette.muted)
                                VStack(alignment: .leading, spacing: 4) { Text(x.name).font(.subheadline.weight(.semibold)); Text(guide: x.whatToDo).font(.subheadline).foregroundStyle(Palette.muted); if let c = x.tip { Label(c, systemImage: "bolt").font(.caption).foregroundStyle(Palette.gold) } }
                            }
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.white.opacity(0.05))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .backdrop()
        .navigationTitle(loc("Challenges"))
    }
}

struct MissionsScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    var body: some View {
        let m = content.pack?.missions ?? []
        List {
            Section {
                Picker(loc("I'm on chapter"), selection: Binding(get: { save.data.chapter }, set: { save.data.chapter = $0; save.data.chapterOrigin = .manual })) { ForEach(1...max(1, content.pack?.chapters.count ?? 5), id: \.self) { Text("\($0)").tag($0) } }
                Toggle(loc("I've finished the story"), isOn: Bindable(save).data.storyFinished).tint(Palette.coral)
            } footer: { Text(save.data.chapterOrigin == .psn ? loc("Worked out from your trophies.") : loc("It keeps the app from telling you things too soon.")) }
            .listRowBackground(Color.white.opacity(0.05))
            ForEach(content.pack?.chapters ?? []) { c in
                Section(loc("Chapter \(c.number)") + (save.isSafe(chapter: c.number, spoils: true) || c.number == save.data.chapter ? ": \(c.name)" : "")) { ForEach(m.filter { $0.chapter == c.number }.sorted { ($0.kind == "main" ? 0 : 1, $0.order) < ($1.kind == "main" ? 0 : 1, $1.order) }) { row($0) } }.listRowBackground(Color.white.opacity(0.05))
            }
            let without = m.filter { $0.chapter == nil }
            if !without.isEmpty { Section(loc("No fixed chapter")) { ForEach(without) { row($0) } }.listRowBackground(Color.white.opacity(0.05)) }
        }
        .scrollContentBackground(.hidden)
        .backdrop()
        .navigationTitle(loc("Missions"))
    }
    private func row(_ x: Mission) -> some View {
        let h = save.isDone("q/" + x.id), v = h || save.isSafe(chapter: x.chapter, spoils: x.nameSpoils) || x.chapter == save.data.chapter && !x.nameSpoils
        return HStack(alignment: .top, spacing: 14) {
            Button { save.toggle("q/" + x.id) } label: { Image(systemName: h ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(h ? Palette.turquoise : Palette.muted) }.buttonStyle(.plain).accessibilityLabel(h ? loc("Done") : loc("Mark as done"))
            VStack(alignment: .leading, spacing: 4) {
                Text(v ? x.name : x.safeName ?? loc("Story mission")).font(.subheadline.weight(.semibold))
                if v { Text(guide: x.safeSummary).font(.caption).foregroundStyle(Palette.muted) }
                HStack(spacing: 12) {
                    if x.kind != "main" { Text(x.chain ?? loc("Optional")).foregroundStyle(Palette.lilac) }
                    if x.missable.status != "no" { Label(loc("Missable"), systemImage: "hourglass").foregroundStyle(Palette.gold) }
                }
                .font(.caption2.weight(.semibold))
            }
        }
    }
}

struct SessionsScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    var body: some View {
        let s = save.data.sessions.reversed().map { $0 }
        List(s) { x in
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text(x.start.formatted(.dateTime.weekday(.wide).day().month().locale(AppContext.locale))).font(.headline); Spacer(); Text(Format.minutes(max(1, Int(x.duration / 60)))).font(.datum) }
                let n = x.doneKeys.compactMap(name)
                Text(n.isEmpty ? loc("Nothing ticked") : n.prefix(6).joined(separator: ", ") + (n.count > 6 ? loc(" and \(n.count - 6) more") : "")).font(.subheadline).foregroundStyle(Palette.muted)
            }
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .overlay { if s.isEmpty { ContentUnavailableView(loc("No sessions yet"), systemImage: "gamecontroller", description: Text(loc("They are saved on their own when you use companion mode."))) } }
        .backdrop()
        .navigationTitle(loc("Your sessions"))
    }
    private func name(_ c: String) -> String? {
        let i = String(c.dropFirst(2))
        return switch c.prefix(2) { case "t/": content.trophyById[i]?.name; case "s/": content.secretById[i]?.name; case "l/": content.placeById[i]?.n; default: nil }
    }
}

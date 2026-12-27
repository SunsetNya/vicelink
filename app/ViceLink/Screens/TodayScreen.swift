import SwiftUI

struct TodayScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @Environment(NewsFeed.self) private var news
    @State private var next: Stop?
    @State private var calculating = false
    @State private var settingClock = false

    private var r: Overview { .init(c: content, p: save, psn: psn) }

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: $nav.today) {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    header
                    Group {
                        if save.onPlayStation, !psn.connected, !psn.hasData { connectCard }
                        now
                        time
                        missables
                        eventBlock
                        recentTrophies
                        easyOnes
                        overviewBlock
                        if let n = news.latest(content).first { newsRow(n) }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 30)
            }
            .ignoresSafeArea(edges: .top)
            .backdrop()
            .refreshable { await psn.sync(content, save) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { profile }.sharedBackgroundVisibility(.hidden)
                ToolbarItem { Button(loc("News"), systemImage: news.hasUnseen(save) ? "bell.badge" : "bell") { nav.today.append(.news) } }
                ToolbarItem { Button(loc("Settings"), systemImage: "gearshape") { nav.today.append(.settings) } }
            }
            .task(id: fingerprint) { await suggest() }
            .sheet(isPresented: $settingClock) { SetClockSheet().presentationDetents([.height(330)]) }
            .destinations()
        }
    }

    private struct Fingerprint: Equatable { var m: [String: Mark]; var c: Int; var r: Int; var pos: MapPoint?; var t: Int }
    private var fingerprint: Fingerprint { .init(m: save.data.marks, c: save.data.chapter, r: content.revision, pos: save.data.position, t: psn.earnedIDs.count) }

    private func suggest() async {
        guard content.ready else { return }
        calculating = next == nil
        next = await Planner.suggest(PlanRequest(minutes: 45, focusKind: .platinum), r.situation).stops.first
        calculating = false
    }

    private var profile: some View {
        Button { if psn.connected || !save.onPlayStation { nav.today.append(.settings) } else { nav.psnSignIn = true } } label: {
            HStack(spacing: 10) {
                Group { if let u = psn.status.avatar { RemotePhoto(url: u, side: 200) } else { Image(systemName: "person.fill").foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.18)) } }.frame(width: 34, height: 34).clipShape(.circle)
                if let n = psn.status.username { Text(n).font(.subheadline.weight(.semibold)).foregroundStyle(.white) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(psn.status.username.map { loc("\($0)'s profile") } ?? loc("Connect PlayStation"))
    }

    // MARK: the sky and the number

    private var header: some View {
        TimelineView(.periodic(from: .now, by: 20)) { t in
            let clock = save.data.clock, m = clock.minute(at: t.date, day: r.day), h = r.platinum
            ZStack(alignment: .bottomLeading) {
                SkyView(minute: m).animation(.linear(duration: 2), value: m)
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                VStack(alignment: .leading, spacing: 6) {
                    TideNumber(value: h, text: "\(Int((h * 100).rounded(.down)))%", size: 104).shadow(color: .black.opacity(0.25), radius: 14, y: 4)
                    Text(loc("of the platinum")).font(.title3.weight(.semibold))
                    HStack(spacing: 16) {
                        Text(loc("\(r.earnedIDs) of \(r.totalTrophies) trophies"))
                        if let s = psn.status.playedSeconds ?? save.data.gameSeconds?.value { Text(loc("\(Format.hours(s)) played")) }
                        if let q = r.minutesLeft, q > 0 { Text(loc("about \(q / 60) h left")) }
                    }
                    .font(.datum)
                    .foregroundStyle(.white.opacity(0.85))
                    HStack(spacing: 12) {
                        Button { settingClock = true } label: { Label(clock.isSet ? LeonidaClock.pattern(Int(m)) + loc(" in Leonida") : loc("Set the in-game time"), systemImage: SkyView.isNight(m) ? "moon.stars" : "sun.max").font(.footnote.weight(.semibold)).monospacedDigit() }.buttonStyle(.glass)
                        if r.platinumOrigin == .psn { OriginTag(origin: .psn, date: psn.status.lastSync) }
                    }
                    .padding(.top, 6)
                }
                .padding(20)
                .padding(.bottom, 26)
            }
            .frame(height: 440)
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(loc("Trophies without the paperwork")).font(.blockTitle)
            Text(loc("Connect your PlayStation account and the app will know which trophies you have, when you earned them and how long you've played.")).foregroundStyle(Palette.muted)
            Button(loc("Connect PlayStation"), systemImage: "link") { nav.psnSignIn = true }.buttonStyle(.glassProminent).tint(Palette.coral)
        }
    }

    @ViewBuilder private var now: some View {
        let pending = save.activeGoal
        VStack(alignment: .leading, spacing: 14) {
            Text(pending == nil ? loc("Up next") : loc("Carry on here")).font(.blockTitle)
            if let a = pending {
                Text(r.title(a.goal)).font(.label(26)).fixedSize(horizontal: false, vertical: true)
                if a.step > 0 { Text(loc("You stopped at step \(a.step + 1)")).foregroundStyle(Palette.muted) }
                buttonRow(a.goal, loc("Resume"))
            } else if let s = next {
                Text(s.title).font(.label(26)).fixedSize(horizontal: false, vertical: true)
                Text(loc("\(s.reason). About \(Format.minutes(Int(s.minutes.rounded(.up)))).")).foregroundStyle(Palette.muted)
                buttonRow(s.goal, loc("Start"))
            } else if calculating { ProgressView() } else { Text(loc("No trophies left to do. Take a look at the mysteries.")).foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func buttonRow(_ o: Goal, _ t: String) -> some View {
        HStack(spacing: 10) {
            Button { save.activate(o); save.openSession(); nav.companion = true } label: { Label(t, systemImage: "gamecontroller.fill").lineLimit(1).fixedSize().padding(.horizontal, 4) }.buttonStyle(.glassProminent).tint(Palette.coral)
            Button { nav.open(o) } label: { Text(loc("View guide")).lineLimit(1).minimumScaleFactor(0.7) }.buttonStyle(.glass)
            if save.activeGoal?.goal == o { Button(loc("Drop"), systemImage: "xmark") { withAnimation { save.drop(o) } }.labelStyle(.iconOnly).buttonStyle(.glass) }
        }
        .controlSize(.large)
        .font(.subheadline.weight(.semibold))
    }

    private var time: some View {
        Block(title: loc("How much time do you have?")) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach([15, 30, 60, 120], id: \.self) { m in
                        NavigationLink(value: Destination.plan(PlanRequest(minutes: m))) { Text(m < 60 ? loc("\(m) min") : "\(m / 60) h").font(.datum).frame(maxWidth: .infinity).frame(height: 46) }.buttonStyle(.plain).glassEffect(.regular.interactive())
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(PlanFocus.allCases) { i in NavigationLink(value: Destination.plan(PlanRequest(minutes: nil, focusKind: i))) { Fact(symbol: i.symbol, text: i.name, color: .white) }.buttonStyle(.plain) } }
            }
            .scrollClipDisabled()
        }
    }

    @ViewBuilder private var missables: some View {
        let p = r.missablesNow
        if let a = p.first {
            NavigationLink(value: Destination.missables) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "hourglass").font(.title2).foregroundStyle(Palette.gold)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.count == 1 ? loc("There is something you can miss") : loc("There are \(p.count) things you can miss")).font(.headline)
                        Text(save.data.settings.hideStory ? a.safeName : a.name).font(.subheadline).foregroundStyle(Palette.muted).multilineTextAlignment(.leading)
                        Text(p.contains(where: \.touchesTrophy) ? loc("May affect a trophy") : p.contains(where: \.affectsCompletion) ? loc("Affects 100%") : loc("None affect trophies or 100%")).font(.caption).foregroundStyle(Palette.gold)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var eventBlock: some View {
        if save.data.clock.isSet {
            TimelineView(.periodic(from: .now, by: 15)) { t in
                let e = r.upcoming(t.date)
                if !e.isEmpty {
                    Block(title: loc("Going by Leonida's clock")) {
                        VStack(spacing: 0) {
                            ForEach(e, id: \.0.id) { x, s in
                                Button { if let l = x.loc { nav.open(.place(l)) } else { nav.today.append(.timedEvents) } } label: {
                                    HStack(spacing: 14) {
                                        Text(x.from).font(.label(17)).monospacedDigit().foregroundStyle(s == 0 ? Palette.turquoise : .white).frame(width: 74, alignment: .leading)
                                        Text(x.safeName).font(.subheadline).multilineTextAlignment(.leading)
                                        Spacer()
                                        Text(s == 0 ? loc("Now") : loc("\(max(1, Int(s / 60))) min")).font(.datum).foregroundStyle(s == 0 ? Palette.turquoise : Palette.muted)
                                    }
                                    .padding(.vertical, 10)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var recentTrophies: some View {
        let t = psn.status.trophies.filter(\.earned).sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }.prefix(8)
        if !t.isEmpty {
            Block(title: loc("Latest trophies")) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(Array(t)) { x in
                            Button { if let f = x.guideID { nav.open(.trophy(f)) } } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    TrophyBadge(metal: x.kind, icon: x.icon, earned: true, side: 84)
                                    Text(x.name).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                                    if let f = x.date { Text(f.formatted(.dateTime.day().month().locale(AppContext.locale))).font(.caption2).foregroundStyle(Palette.muted) }
                                }
                                .frame(width: 96, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder private var easyOnes: some View {
        let f = r.easyOnes.prefix(4)
        if !f.isEmpty { Block(title: loc("Quick trophies")) { VStack(spacing: 0) { ForEach(Array(f)) { t in NavigationLink(value: Destination.trophy(t.id)) { TrophyRow(trophy: t) }.buttonStyle(.plain) } } } }
    }

    private var overviewBlock: some View {
        let c = r.completion, s = r.secrets, o = r.optional
        return Block(title: loc("Everything still ahead")) {
            VStack(spacing: 18) {
                meter(loc("Platinum"), r.platinum, loc("\(r.earnedIDs) of \(r.totalTrophies)"), Palette.coral, r.platinumOrigin) { nav.tab = .goals }
                meter(loc("Game's 100%"), c.0, loc("\(content.completion.count { r.isComplete($0) }) of \(content.completion.count) requirements"), Palette.gold, c.1) { nav.tab = .goals }
                meter(loc("Mysteries and secrets"), Double(s.0) / Double(max(1, s.1)), loc("\(s.0) of \(s.1)"), Palette.turquoise, .manual) { nav.tab = .mysteries }
                meter(loc("Optional content"), Double(o.0) / Double(max(1, o.1)), loc("\(o.0) of \(o.1)"), Palette.lilac, .manual) { nav.tab = .map }
            }
        }
    }

    private func meter(_ t: String, _ v: Double, _ d: String, _ c: Color, _ o: Origin, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int((v * 100).rounded(.down)))%").font(.label(17)).monospacedDigit().foregroundStyle(c)
                }
                MeterBar(value: v, color: c)
                HStack { Text(d).font(.caption.monospacedDigit()).foregroundStyle(Palette.muted); Spacer(); if o == .estimated || o == .capture { OriginTag(origin: o) } }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func newsRow(_ n: NewsItem) -> some View {
        NavigationLink(value: Destination.news) {
            VStack(alignment: .leading, spacing: 6) {
                Text(loc("News")).font(.blockTitle)
                Text(save.data.settings.hideStory && n.spoilsStory ? loc("There is a discovery with spoilers") : n.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Text(n.date).font(.caption).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct SetClockSheet: View {
    @Environment(SaveGame.self) private var save
    @Environment(GameContent.self) private var content
    @Environment(\.dismiss) private var close
    @State private var clockTime = 12
    @State private var minute = 0

    var body: some View {
        let day = save.data.settings.minutesPerDay ?? content.pack?.realMinutesPerDay ?? LeonidaClock.standardDay
        NavigationStack {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    Picker(loc("Hour"), selection: $clockTime) { ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).font(.label(22)).tag($0) } }.pickerStyle(.wheel)
                    Text(":").font(.label(22))
                    Picker(loc("Minute"), selection: $minute) { ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).font(.label(22)).tag($0) } }.pickerStyle(.wheel)
                }
                Text(loc("Check it on the character's phone. A day in Leonida lasts about \(Int(day)) real minutes and runs faster at night; missions work differently.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .navigationTitle(loc("In-game time"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(save.data.clock.paused ? loc("Continue") : loc("Pause"), systemImage: save.data.clock.paused ? "play.fill" : "pause.fill") { save.data.clock.pause(!save.data.clock.paused, day: day); close() }.disabled(!save.data.clock.isSet) }
                ToolbarItem(placement: .confirmationAction) { Button(loc("Set"), systemImage: "checkmark") { save.data.clock.put(Double(clockTime * 60 + minute)); close() } }
            }
            .onAppear { let m = Int(save.data.clock.minute(day: day)); clockTime = m / 60 % 24; minute = m % 60 }
        }
    }
}

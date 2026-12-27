import SwiftUI

/// For keeping the iPhone next to you while playing: large type, one step at a time and the buttons within reach of your thumb.
struct CompanionView: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @Environment(PSNCaptures.self) private var captures
    @Environment(\.dismiss) private var close
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showList = false
    @State private var forward = true
    @State private var timerShown = false

    private var r: Overview { .init(c: content, p: save, psn: psn) }

    private func steps(_ o: Goal) -> [Walkthrough.Step] { Walkthrough.steps(o, content, save) }

    var body: some View {
        let a = save.activeGoal
        ZStack {
            Palette.backdrop.ignoresSafeArea()
            if let a {
                let p = steps(a.goal), i = min(a.step, max(0, p.count - 1))
                if height == .compact { HStack(spacing: 0) { map(p, i); VStack(spacing: 0) { header(a); centerPanel(a, p, i); controls(a, p, i) } } } else { VStack(spacing: 0) { header(a); map(p, i); centerPanel(a, p, i); controls(a, p, i) } }
            } else { emptyState }
            TrophyCelebrations().zIndex(5)
        }
        .statusBarHidden(height == .compact)
        .persistentSystemOverlays(height == .compact ? .hidden : .automatic)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = save.data.settings.keepScreenOn; save.openSession() }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task {
            // While playing, new screenshots are checked every half minute and trophies every five.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await captures.look(content, save, limit: 5)
                await psn.syncIfDue(content, save, every: 290)
            }
        }
        .sheet(isPresented: $showList) { ActiveGoalsList().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $timerShown) { TimerSheet().presentationDetents([.medium]) }
    }

    private func header(_ a: ActiveGoal) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button(loc("Close"), systemImage: "chevron.down") { close() }.labelStyle(.iconOnly).buttonStyle(.glass)
                if height == .compact { goalHeading(a) } else { Spacer(minLength: 0) }
                Button(loc("Timer"), systemImage: save.data.reminders.contains { $0.dueDate > .now } ? "timer.circle.fill" : "timer") { timerShown = true }.labelStyle(.iconOnly).buttonStyle(.glass)
                Button { showList = true } label: { Label("\(save.data.activeGoals.count)", systemImage: "list.bullet").font(.datum) }.buttonStyle(.glass).accessibilityLabel(loc("Active goals: \(save.data.activeGoals.count)"))
            }
            .controlSize(.large)
            if height != .compact { goalHeading(a) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func goalHeading(_ a: ActiveGoal) -> some View {
        if case .trophy(let i) = a.goal, let t = content.trophyById[i] { trophyHeading(t) } else { Text(r.title(a.goal)).font(.headline).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading) }
    }

    /// The trophy being worked on, with its artwork and its name exactly as the console shows it.
    private func trophyHeading(_ t: Trophy) -> some View {
        let s = psn.trophy(t.id), n = s?.name ?? t.name
        return HStack(spacing: 10) {
            TrophyBadge(metal: t.kind, icon: s?.icon ?? t.artwork, earned: true, side: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(n).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                Text(n == t.englishName ? t.kind.label : t.englishName).font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func map(_ p: [Walkthrough.Step], _ i: Int) -> some View {
        // If this step has no place, the last one given still applies. Not the one for getting something first: it would confuse where the trophy is done.
        if !p.isEmpty, let s = p[i].spot ?? p[...i].last(where: { $0.spot != nil && !$0.isPrerequisite })?.spot, let u = content.point(for: s) {
            MiniMap(point: u, zoom: s.precision == "area" ? 8 : 9.2, pin: "landmark", fuzzy: s.precision == "area")
                .frame(maxWidth: height == .compact ? 300 : .infinity, maxHeight: height == .compact ? .infinity : 210)
                .overlay(alignment: .bottomLeading) { Button { nav.showOnMap(save.activeGoal.map { r.title($0.goal) } ?? s.name, [s]); close() } label: { Label(s.name, systemImage: "map").font(.footnote.weight(.semibold)).lineLimit(1) }.buttonStyle(.glass).padding(12) }
                .clipShape(.rect(cornerRadius: height == .compact ? 0 : 28, style: .continuous))
                .padding(.horizontal, height == .compact ? 0 : 12)
                .ignoresSafeArea(edges: height == .compact ? .all : [])
        }
    }

    @ViewBuilder private func centerPanel(_ a: ActiveGoal, _ p: [Walkthrough.Step], _ i: Int) -> some View {
        if p.isEmpty { Spacer(); Text(loc("This guide has no steps.")).foregroundStyle(Palette.muted); Spacer() } else {
            let x = p[i]
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack { Text(loc("Step \(i + 1) of \(p.count)")).font(.datum).foregroundStyle(Palette.coral); Spacer(); if let t = x.title, !t.isEmpty { Text(t).font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).lineLimit(1) } }
                    let lines = x.text.split(separator: "\n").map(String.init), letter: CGFloat = (save.data.settings.largeText ? 34 : 27) - (lines.count > 2 ? 5 : 0)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                if lines.count > 1 { Circle().fill(Palette.coral).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] + letter * 0.18 } }
                                Text(guide: l).font(.system(size: letter, weight: .semibold)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    if let y = x.help { Text(guide: y).font(.system(size: save.data.settings.largeText ? 22 : 18)).foregroundStyle(Palette.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
                    if let h = x.timeWindow { TimeWindowCountdown(timeWindow: h) }
                    ForEach(x.codes, id: \.self) { c in VStack(alignment: .leading) { Text(c.what).font(.subheadline).foregroundStyle(Palette.muted); Text(c.value).font(.system(size: 54, weight: .heavy, design: .monospaced)).foregroundStyle(Palette.gold).minimumScaleFactor(0.4).lineLimit(2) } }
                    if x.hidden, let e = x.stage, let n = HintLevel(rawValue: save.level(e) + 1) { Button { withAnimation { save.reveal(e, n.rawValue) } } label: { Label(n.buttonTitle, systemImage: "eye") }.buttonStyle(.glass).controlSize(.large) }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id("\(a.id)\(i)")
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity), removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            .gesture(DragGesture(minimumDistance: 40).onEnded { g in if abs(g.translation.width) > abs(g.translation.height) * 1.6 { moveStep(a, p, i, g.translation.width < 0 ? 1 : -1) } })
        }
    }

    private func controls(_ a: ActiveGoal, _ p: [Walkthrough.Step], _ i: Int) -> some View {
        let isLast = i >= p.count - 1
        return VStack(spacing: 14) {
            if p.count > 1 { HStack(spacing: 4) { ForEach(p.indices, id: \.self) { Capsule().fill($0 <= i ? Palette.coral : .white.opacity(0.15)).frame(height: 4) } } }
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button { moveStep(a, p, i, -1) } label: { Image(systemName: "chevron.left").font(.title2.bold()).frame(width: 76, height: 68) }.buttonStyle(.plain).glassEffect(.regular.interactive()).disabled(i == 0).opacity(i == 0 ? 0.4 : 1).accessibilityLabel(loc("Previous step"))
                    Button { if isLast { finish(a) } else { moveStep(a, p, i, 1) } } label: {
                        Label(isLast ? loc("Done") : loc("Next"), systemImage: isLast ? "checkmark" : "chevron.right").font(.title3.weight(.bold)).frame(maxWidth: .infinity).frame(height: 68)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(isLast ? Palette.turquoise.opacity(0.75) : Palette.coral.opacity(0.85)).interactive())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .sensoryFeedback(.impact(weight: .medium), trigger: i)
    }

    private func moveStep(_ a: ActiveGoal, _ p: [Walkthrough.Step], _ i: Int, _ d: Int) {
        guard p.indices.contains(i + d) else { return }
        forward = d > 0
        withAnimation(.spring(duration: 0.38)) { _ = Walkthrough.moveStep(d, content, save) }
    }

    private func finish(_ a: ActiveGoal) {
        switch a.goal {
        case .secret(let i): if let s = content.secretById[i] { save.markSecret(s, true) }
        case .completion: break
        case .trophy: if psn.connected { Task { await psn.sync(content, save) } } else { save.setMark(a.goal.key, true) }
        case .place: save.setMark(a.goal.key, true)
        }
        if case .place(let i) = a.goal, let l = content.placeById[i] { save.data.position = l.point }
        withAnimation(.spring) { save.drop(a.goal) }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            Text(loc("No goal")).font(.label(30))
            Text(loc("Pick a plan for the time you have and we'll follow it step by step.")).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            Button(loc("Continue my platinum")) { close(); nav.tab = .today; nav.today = [.plan(PlanRequest(minutes: 60))] }.buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.large)
            Spacer()
            HStack { Button(loc("End session")) { save.closeSession(); close() }; Spacer(); Button(loc("Close")) { close() } }.font(.subheadline.weight(.semibold))
        }
        .padding(28)
    }
}

struct ActiveGoalsList: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(\.dismiss) private var close
    var body: some View {
        let r = Overview(c: content, p: save, psn: psn)
        NavigationStack {
            List {
                ForEach(save.data.activeGoals) { a in
                    Button { save.activate(a.goal); close() } label: { HStack { VStack(alignment: .leading) { Text(r.title(a.goal)).font(.headline); Text(loc("Step \(a.step + 1)")).font(.caption).foregroundStyle(.secondary) }; Spacer(); if a.id == save.activeGoal?.id { Image(systemName: "gamecontroller.fill").foregroundStyle(Palette.coral) } } }.buttonStyle(.plain).listRowBackground(Color.clear)
                }
                .onDelete { save.data.activeGoals.remove(atOffsets: $0) }
                .onMove { save.data.activeGoals.move(fromOffsets: $0, toOffset: $1) }
                if let s = save.openPlaySession { Section(loc("This session")) { LabeledContent(loc("Started"), value: s.start.formatted(date: .omitted, time: .shortened)); LabeledContent(loc("Earned"), value: "\(s.doneKeys.count)"); Button(loc("End session"), role: .destructive) { save.closeSession(); close() } }.listRowBackground(Color.white.opacity(0.06)) }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(loc("Active goals"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct TimerSheet: View {
    @Environment(SaveGame.self) private var save
    @Environment(\.dismiss) private var close
    @State private var minutes = 10
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                TimelineView(.periodic(from: .now, by: 1)) { t in
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(save.data.reminders.filter { $0.dueDate > t.date }) { a in
                            HStack { VStack(alignment: .leading) { Text(a.dueDate, style: .timer).font(.label(26)).monospacedDigit(); Text(a.title).font(.footnote).foregroundStyle(Palette.muted) }; Spacer(); Button(loc("Remove"), systemImage: "xmark") { Reminders.remove(a, save) }.labelStyle(.iconOnly).buttonStyle(.glass) }
                        }
                    }
                }
                Stepper(loc("\(minutes) minutes"), value: $minutes, in: 1...180).font(.title3.weight(.semibold))
                HStack { ForEach([3, 5, 15, 48], id: \.self) { m in Button("\(m)") { minutes = m }.buttonStyle(.glass).frame(maxWidth: .infinity) } }
                Button { let m = minutes; Task { await Reminders.schedule(loc("\(m) minutes have passed"), after: Double(m) * 60, save); close() } } label: { Text(loc("Start")).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.large)
            }
            .padding(22)
            .navigationTitle(loc("Timer"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

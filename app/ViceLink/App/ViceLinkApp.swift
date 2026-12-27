import BackgroundTasks
import SwiftUI

/// What the app, the shortcuts and the Lock Screen buttons share.
enum AppModel {
    static let content = GameContent()
    static let save = SaveGame()
    static let psn = PSNSync()
    static let nav = Navigator()
    static let captures = PSNCaptures()
    static let news = NewsFeed()
}

@main
struct ViceLinkApp: App {
    private let content = AppModel.content
    private let save = AppModel.save
    private let psn = AppModel.psn
    private let nav = AppModel.nav
    private let captures = AppModel.captures
    private let news = AppModel.news
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(content)
                .environment(save)
                .environment(psn)
                .environment(nav)
                .environment(captures)
                .environment(news)
                .preferredColorScheme(.dark)
                .tint(Palette.coral)
                .environment(\.locale, save.wording >= 0 ? AppContext.locale : .current)
        }
        .onChange(of: phase) { _, f in
            switch f {
            case .active: Task { await psn.syncIfDue(content, save); await captures.look(content, save); await news.refreshIfDue(content) }
            case .background: Task { await save.saveNow() }; Self.schedule()
            default: break
            }
        }
        .backgroundTask(.appRefresh("vicelink.sync")) {
            await Self.schedule()
            await runInBackground()
        }
    }

    private func runInBackground() async {
        if !content.ready { await content.load() }
        await psn.syncIfDue(content, save, every: 900)
        await captures.look(content, save)
        await save.saveNow()
    }

    private static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: "vicelink.sync")
        r.earliestBeginDate = .now.addingTimeInterval(1800)
        try? BGTaskScheduler.shared.submit(r)
    }
}

struct RootView: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @Environment(NewsFeed.self) private var news
    @Environment(PSNCaptures.self) private var captures

    var body: some View {
        @Bindable var nav = nav
        ZStack {
            if content.ready {
                TabView(selection: $nav.tab) {
                    Tab(loc("Today"), systemImage: "sun.horizon.fill", value: AppTab.today) { TodayScreen() }
                    Tab(loc("Map"), systemImage: "map.fill", value: AppTab.map) { MapScreen() }
                    Tab(loc("Goals"), systemImage: "trophy.fill", value: AppTab.goals) { GoalsScreen() }
                    Tab(loc("Mysteries"), systemImage: "eye.fill", value: AppTab.mysteries) { MysteriesScreen() }
                    Tab(value: AppTab.search, role: .search) { SearchScreen() }
                }
                .id(save.wording)
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory(isEnabled: save.activeGoal != nil && nav.tab != .map) { ActiveGoalBar() }
                .transition(.opacity)
            } else { LaunchView(failure: content.failure) { Task { await content.load() } } }
            if let u = captures.lastChange { CaptureBanner(change: u).frame(maxHeight: .infinity, alignment: .top).zIndex(4).transition(.move(edge: .top).combined(with: .opacity)) }
            // With the guide open, the celebration shows on top of it instead of here behind it.
            if !nav.companion { TrophyCelebrations().zIndex(5) }
        }
        .animation(.easeOut(duration: 0.4), value: content.ready)
        .animation(.spring(duration: 0.5), value: captures.lastChange)
        .onChange(of: LiveSession.status(content, save), initial: true) { _, e in LiveSession.put(e) }
        .fullScreenCover(isPresented: $nav.companion) { CompanionView() }
        .sheet(isPresented: $nav.psnSignIn) { PSNSignIn() }
        .fullScreenCover(isPresented: Binding(get: { content.ready && !save.data.welcomeSeen }, set: { if !$0 { save.data.welcomeSeen = true } })) { WelcomeView() }
        .task {
            await content.load()
            if let p = content.pack { await SearchEngine.shared.prepare(p, content.places, content.categories) }
            await psn.syncIfDue(content, save)
            await captures.look(content, save)
            await news.refreshIfDue(content)
        }
        // Another language or console: the guides are read again and the screens are written again.
        .onChange(of: save.wording) { Task { await content.load() } }
        .onChange(of: content.revision) { _, r in
            guard r > 1, let p = content.pack else { return }
            let l = content.places, c = content.categories
            Task { await SearchEngine.shared.prepare(p, l, c) }
        }
        .onOpenURL { u in if let h = u.host() { nav.openScreen(h, content, save) } }
        #if targetEnvironment(simulator)
        // The test pictures open each screen without touching anything.
        .onChange(of: content.ready) { _, l in
            let a = ProcessInfo.processInfo.arguments
            guard l else { return }
            if let i = a.firstIndex(of: "-open"), a.indices.contains(i + 1) { nav.openScreen(a[i + 1], content, save) }
            if a.contains("celebration") { psn.newTrophies = [PSNTrophy(id: 0, spanishName: "Colección a resguardo", englishName: "Little Boxes", spanishDetail: "Compra todos los garajes.", englishDetail: "Buy every garage.", kind: .bronze, hidden: false, earned: true, rarity: 13.3)] }
            // -earn id seconds: the trophy arrives with its guide open, as it does while playing.
            if let k = a.firstIndex(of: "-earn"), a.indices.contains(k + 2) {
                save.activate(.trophy(a[k + 1]))
                save.openSession()
                nav.companion = true
                Task { try? await Task.sleep(for: .seconds(Double(a[k + 2]) ?? 5)); psn.simulate(a[k + 1], content, save) }
            }
            if let j = a.firstIndex(of: "-place"), a.indices.contains(j + 1) { nav.open(.place(a[j + 1])) }
        }
        #endif
    }
}

/// A PS5 screenshot has just updated the progress.
private struct CaptureBanner: View {
    var change: PSNCaptures.Change
    @Environment(PSNCaptures.self) private var captures
    @Environment(SaveGame.self) private var save
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "camera.viewfinder").font(.title3).foregroundStyle(Palette.turquoise)
            VStack(alignment: .leading, spacing: 2) {
                Text(change.percent.map { loc("You're at \($0.formatted(.number.precision(.fractionLength(0...1))))%") } ?? loc("Progress read from your screenshot")).font(.subheadline.weight(.bold))
                Text(change.lines.isEmpty ? loc("No changes in the requirements") : change.lines.prefix(2).joined(separator: ", ") + (change.lines.count > 2 ? loc(" and \(change.lines.count - 2) more") : "")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button(loc("Undo")) { captures.undo(save) }.font(.footnote.weight(.semibold)).buttonStyle(.glass)
        }
        .padding(14)
        .glassEffect(in: .rect(cornerRadius: 24))
        .padding(.horizontal, 12)
        .task(id: change.id) { try? await Task.sleep(for: .seconds(7)); if !Task.isCancelled { captures.seen() } }
        .sensoryFeedback(.success, trigger: change.id)
    }
}

/// What you are doing right now, always one tap away, like the song that is playing.
private struct ActiveGoalBar: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    var body: some View {
        if let a = save.activeGoal {
            Button { nav.companion = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "gamecontroller.fill").foregroundStyle(Palette.coral)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Overview(c: content, p: save, psn: psn).title(a.goal)).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(loc("Step \(a.step + 1)")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.up").font(.footnote.bold()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct LaunchView: View {
    var failure: String?
    var again: () -> Void
    var body: some View {
        ZStack {
            Palette.backdrop.ignoresSafeArea()
            VStack(spacing: 22) {
                Image("Flamingo").resizable().scaledToFill().frame(width: 132, height: 132).clipShape(.rect(cornerRadius: 32, style: .continuous))
                if let f = failure { Text(f).multilineTextAlignment(.center).foregroundStyle(Palette.muted); Button(loc("Try again"), action: again).buttonStyle(.glassProminent) } else { ProgressView().tint(.white) }
            }
            .padding(40)
        }
    }
}

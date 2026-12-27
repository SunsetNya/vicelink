import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @Environment(NewsFeed.self) private var news
    @Environment(PSNCaptures.self) private var captures
    @State private var importing = false
    @State private var backup: URL?
    @State private var erase = false
    @State private var failure: String?
    @State private var expires: Date?

    var body: some View {
        @Bindable var p = save
        Form {
            Section {
                Picker(loc("Language"), selection: $p.data.settings.language) { Text(loc("Same as the iPhone")).tag(AppLanguage?.none); ForEach(AppLanguage.allCases) { Text(verbatim: $0.name).tag(AppLanguage?.some($0)) } }
                Picker(loc("I play on"), selection: $p.data.settings.console) { ForEach(Console.allCases) { Text(verbatim: $0.name).tag(Console?.some($0)) } }
            } footer: { Text(loc("The guides show the buttons of your controller.")) }
            if save.onPlayStation { Section("PlayStation") {
                if psn.connected || psn.hasData {
                    LabeledContent(loc("Account"), value: psn.status.username ?? loc("Connected"))
                    if let s = psn.status.lastSync { LabeledContent(loc("Last sync"), value: s.formatted(.relative(presentation: .named).locale(AppContext.locale))) }
                    if let c = expires { LabeledContent(loc("Sign in again before"), value: c.formatted(.dateTime.day().month(.wide).locale(AppContext.locale))) }
                    Button(loc("Sync now")) { Task { await psn.sync(content, save) } }.disabled(psn.working)
                    if !psn.connected { Button(loc("Sign in again")) { nav.psnSignIn = true } }
                    Button(loc("Disconnect"), role: .destructive) { Task { await psn.signOut() } }
                } else { Button(loc("Connect PlayStation")) { nav.psnSignIn = true } }
                if psn.connected { Toggle(loc("Read my PS5 screenshots"), isOn: $p.data.settings.readCapturesEnabled) }
                if let f = psn.failure ?? captures.failure { Text(f).font(.footnote).foregroundStyle(Palette.gold) }
            } }
            Section(loc("Hints and spoilers")) {
                Picker(loc("Starting help level"), selection: $p.data.settings.hintLevel) { ForEach(HintLevel.allCases) { Text($0.name).tag($0.rawValue) } }
                Toggle(loc("Hide what I haven't played"), isOn: $p.data.settings.hideStory)
                NavigationLink(loc("Chapter and missions"), value: Destination.missions)
            }
            Section(loc("While I play")) {
                Toggle(loc("Keep the screen on"), isOn: $p.data.settings.keepScreenOn)
                Toggle(loc("Larger text"), isOn: $p.data.settings.largeText)
                Stepper(loc("One in-game day: \(Int(save.data.settings.minutesPerDay ?? content.pack?.realMinutesPerDay ?? LeonidaClock.standardDay)) min"), value: Binding(get: { save.data.settings.minutesPerDay ?? content.pack?.realMinutesPerDay ?? LeonidaClock.standardDay }, set: { save.data.settings.minutesPerDay = $0 }), in: 48...240, step: 4)
                NavigationLink(loc("Your sessions"), value: Destination.sessions)
                NavigationLink(loc("Read progress screenshots"), value: Destination.captures)
            }
            Section {
                Toggle(loc("Day and night follow the in-game clock"), isOn: $p.data.settings.mapFollowsClock)
                Toggle(loc("I have the Ultimate Edition"), isOn: $p.data.settings.ultimateEdition)
            } header: { Text(loc("Map")) } footer: { Text(loc("The map ships inside the app and works offline.")) }
            Section(loc("Content")) {
                LabeledContent(loc("Places on the map"), value: content.places.count.formatted())
                LabeledContent(loc("Mysteries and secrets"), value: content.secrets.count.formatted())
                LabeledContent(loc("Guides prepared"), value: content.pack.flatMap { NewsFeed.day($0.generated) }?.formatted(.dateTime.day().month(.wide).year().locale(AppContext.locale)) ?? "")
                Button(loc("Check for news")) { Task { await news.refresh(content) } }.disabled(news.working)
                if let m = news.message { Text(m).font(.footnote).foregroundStyle(.secondary) }
            }
            Section(loc("Your progress")) {
                Button(loc("Save a copy")) { do { backup = try save.backup() } catch { failure = error.localizedDescription } }
                Button(loc("Restore a copy")) { importing = true }
                Button(loc("Erase all my progress"), role: .destructive) { erase = true }
                if let f = failure { Text(f).font(.footnote).foregroundStyle(Palette.gold) }
            }
            Section {
                Link(loc("Open GTA 6 Map, by fbritoferreira (CC BY 4.0)"), destination: URL(string: "https://github.com/fbritoferreira/gta6")!)
                Link("Mysteries of Leonida (CC BY 4.0)", destination: URL(string: "https://github.com/BeCyberNL/MysteriesOfLeonida")!)
                Link(loc("GTA6Help and GTAVIMap, by jeanropke"), destination: URL(string: "https://gta6help.com/map/data/")!)
                Link(loc("GTADB and contributors (CC BY 4.0)"), destination: URL(string: "https://map.gtadb.org")!)
                Link("GTA6SafeCode (CC BY 4.0)", destination: URL(string: "https://gta6safecode.com")!)
                Link("MapLibre Native (BSD)", destination: URL(string: "https://maplibre.org")!)
                NavigationLink(loc("Licenses"), value: Destination.licenses)
            } header: { Text(loc("Thanks to")) } footer: { Text(loc("Rockstar does not publish GTA VI stats and has no official app, so your progress comes from PlayStation and your screenshots. The data has been translated, summarised and combined.")) }
            Section {
                LabeledContent(loc("Version"), value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                Link(loc("Source code and new versions"), destination: URL(string: "https://github.com/SunsetNya/vicelink")!)
                Link(loc("Report a bug or wrong data"), destination: URL(string: "https://github.com/SunsetNya/vicelink/issues")!)
            } header: { Text(loc("About ViceLink")) } footer: { Text(loc("Free and open source. A fan-made app, not affiliated with Rockstar Games, Take-Two Interactive or Sony. Grand Theft Auto and Leonida are trademarks of their owners.")) }
        }
        .scrollContentBackground(.hidden)
        .backdrop()
        .tint(Palette.coral)
        .navigationTitle(loc("Settings"))
        .navigationBarTitleDisplayMode(.inline) // a large title ends up on top of the list when the language changes
        .task { expires = await PSNClient.shared.connectionExpires }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in do { try save.restore(from: r.get()); failure = nil } catch { failure = loc("That file is not a ViceLink copy.") } }
        .sheet(item: $backup) { u in ShareSheet(url: u).presentationDetents([.medium]) }
        .confirmationDialog(loc("Your marks, notes and markers will be erased. This cannot be undone."), isPresented: $erase, titleVisibility: .visible) { Button(loc("Erase everything"), role: .destructive) { save.eraseAll() } }
    }
}

/// The license notices that have to be distributed with the app.
struct LicensesScreen: View {
    private static let text = Bundle.main.url(forResource: "licenses", withExtension: "txt", subdirectory: "data").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    var body: some View {
        ScrollView { Text(Self.text).font(.caption.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(20) }
            .backdrop()
            .navigationTitle(loc("Licenses"))
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

private struct ShareSheet: View {
    var url: URL
    var body: some View { VStack(spacing: 18) { Image(systemName: "doc.badge.arrow.up").font(.largeTitle).foregroundStyle(Palette.coral); Text(url.lastPathComponent).font(.headline); ShareLink(loc("Save or send"), item: url).buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.large) }.padding(30) }
}

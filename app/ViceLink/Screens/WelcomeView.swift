import SwiftUI

struct WelcomeView: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(\.dismiss) private var close
    @State private var page = 0
    @State private var signIn = false

    var body: some View {
        ZStack {
            SkyView(minute: [1100.0, 1150, 1215, 1262, 1500][min(page, 4)]).ignoresSafeArea().animation(.easeInOut(duration: 1.6), value: page)
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    slide { Image("Flamingo").resizable().scaledToFill().frame(width: 150, height: 150).clipShape(.rect(cornerRadius: 36, style: .continuous)); title("ViceLink", loc("Your companion in Leonida. Leave it next to the controller and it tells you what to do, where it is and which secrets are left.")) }.tag(0)
                    slide {
                        title(loc("Make it yours"), loc("You can change both later in Settings."))
                        VStack(alignment: .leading, spacing: 10) {
                            Text(loc("Language")).font(.headline)
                            HStack(spacing: 10) { ForEach(AppLanguage.allCases) { l in choice(l.name, nil, (save.data.settings.language ?? .ofThePhone) == l) { save.data.settings.language = l } } }
                            Text(loc("I play on")).font(.headline).padding(.top, 12)
                            HStack(spacing: 10) { ForEach(Console.allCases) { c in choice(c.name, c.symbol, (save.data.settings.console ?? .playstation) == c) { save.data.settings.console = c } } }
                            Text(loc("The guides show the buttons of your controller.")).font(.footnote).foregroundStyle(.white.opacity(0.75))
                        }
                    }.tag(1)
                    slide {
                        title(loc("How far are you?"), loc("So I don't tell you anything too soon."))
                        Picker(loc("Chapter"), selection: Bindable(save).data.chapter) { ForEach(1...max(1, content.pack?.chapters.count ?? 5), id: \.self) { Text(loc("Chapter \($0)")).tag($0) } }.pickerStyle(.wheel).frame(height: 130)
                        Toggle(loc("I've finished the story"), isOn: Bindable(save).data.storyFinished).padding(16).glassEffect(in: .rect(cornerRadius: 20))
                    }.tag(2)
                    slide {
                        title(loc("How much help do you want?"), loc("This is the starting point. You can ask for more in each mystery."))
                        VStack(spacing: 10) {
                            ForEach(HintLevel.allCases) { n in
                                let on = save.data.settings.hintLevel == n.rawValue
                                Button { save.data.settings.hintLevel = n.rawValue } label: { HStack { VStack(alignment: .leading, spacing: 3) { Text(n.name).font(.headline); Text(n.explanation).font(.footnote).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }; Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3) }.padding(16).contentShape(.rect) }.buttonStyle(.plain).glassEffect(on ? .regular.tint(Palette.coral.opacity(0.6)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 20))
                            }
                        }
                        .sensoryFeedback(.selection, trigger: save.data.settings.hintLevel)
                    }.tag(3)
                    if save.onPlayStation { slide {
                        title(loc("Let it fill in on its own"), loc("Connect PlayStation and your trophies, play time and progress screenshots will arrive on their own."))
                        VStack(spacing: 12) {
                            Button { signIn = true } label: { Label(psn.connected ? loc("Connected as \(psn.status.username ?? loc("your account"))") : loc("Connect PlayStation"), systemImage: psn.connected ? "checkmark.circle.fill" : "link").frame(maxWidth: .infinity) }.buttonStyle(.glass).disabled(psn.connected)
                            Text(loc("You can also leave it for later: it's in Settings.")).font(.footnote).foregroundStyle(.white.opacity(0.75))
                        }
                        .controlSize(.large)
                    }.tag(4) }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                Button { if page < pages - 1 { withAnimation { page += 1 } } else { save.data.welcomeSeen = true; close() } } label: { Text(page < pages - 1 ? loc("Continue") : loc("Start")).font(.headline).frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.extraLarge).padding(.horizontal, 24).padding(.bottom, 18)
            }
        }
        .foregroundStyle(.white)
        .sheet(isPresented: $signIn) { PSNSignIn() }
        .interactiveDismissDisabled()
    }

    private var pages: Int { save.onPlayStation ? 5 : 4 }

    private func choice(_ t: String, _ s: String?, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { HStack(spacing: 7) { if let s { Image(systemName: s) }; Text(verbatim: t).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading); Image(systemName: on ? "checkmark.circle.fill" : "circle") }.font(.subheadline.weight(.semibold)).padding(.horizontal, 13).padding(.vertical, 17).contentShape(.rect) }.buttonStyle(.plain).glassEffect(on ? .regular.tint(Palette.coral.opacity(0.7)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 20))
    }

    private func title(_ t: String, _ d: String) -> some View { VStack(spacing: 12) { Text(t).font(.label(34, .black)).multilineTextAlignment(.center); Text(d).font(.body.weight(.medium)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.88)) }.shadow(color: .black.opacity(0.3), radius: 10) }
    private func slide<C: View>(@ViewBuilder _ c: () -> C) -> some View { VStack(spacing: 26) { Spacer(); c(); Spacer() }.padding(.horizontal, 26).padding(.bottom, 30) }
}

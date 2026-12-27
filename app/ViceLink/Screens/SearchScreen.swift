import SwiftUI

struct SearchScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(Navigator.self) private var nav
    @Environment(PSNSync.self) private var psn
    @State private var text = ""
    @State private var results: [SearchResult] = []
    @State private var searching = false
    @State private var answer: QuickAnswer?
    private var examples: [String] { [loc("Secrets that show up at 3 in the morning"), loc("Trophies I can miss"), loc("President Russo's bunker"), loc("The hotel safe"), loc("Time travel"), loc("Ghosts")] }

    var body: some View {
        @Bindable var nav = nav
        NavigationStack(path: $nav.search) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if text.isEmpty {
                        Block(title: loc("Describe it the way you remember it")) { VStack(alignment: .leading, spacing: 0) { ForEach(examples, id: \.self) { e in Button { text = e } label: { HStack { Image(systemName: "magnifyingglass").foregroundStyle(Palette.coral); Text(e).multilineTextAlignment(.leading); Spacer() }.padding(.vertical, 12).contentShape(.rect) }.buttonStyle(.plain) } } }
                        let f = save.data.favorites.sorted()
                        if !f.isEmpty { Block(title: loc("Your favorites"), symbol: "bookmark") { VStack(spacing: 0) { ForEach(f, id: \.self) { c in if let o = goal(c) { Button { nav.open(o) } label: { HStack { Text(Overview(c: content, p: save, psn: psn).title(o)).font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary) }.padding(.vertical, 12).contentShape(.rect) }.buttonStyle(.plain) } } } } }
                    } else {
                        if let r = answer {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(guide: r.text).fixedSize(horizontal: false, vertical: true)
                                ForEach(r.secrets.compactMap { content.secretById[$0] }) { s in Button { nav.search.append(.secret(s.id)) } label: { SecretRow(secret: s) }.buttonStyle(.plain) }
                            }
                            .padding(16)
                            .background(Palette.panel, in: .rect(cornerRadius: 22, style: .continuous))
                        }
                        ForEach([(SearchResult.Variant.secret, loc("Mysteries and secrets")), (.trophy, loc("Trophies")), (.completion, "100 %"), (.code, loc("Codes")), (.place, loc("On the map")), (.mission, loc("Missions"))], id: \.0) { c, t in
                            let l = results.filter { $0.variant == c }.prefix(c == .place ? 12 : 8)
                            if !l.isEmpty { Block(title: t) { VStack(spacing: 0) { ForEach(Array(l)) { r in Button { open(r) } label: { ResultRow(result: r).padding(.vertical, 10) }.buttonStyle(.plain) } } } }
                        }
                        if results.isEmpty, !searching { ContentUnavailableView.search(text: text) }
                    }
                }
                .padding(20)
            }
            .backdrop()
            .navigationTitle(loc("Search"))
            .destinations()
        }
        .searchable(text: $text, prompt: loc("A secret, a trophy, a place…"))
        .task(id: text) {
            guard !text.isEmpty else { results = []; answer = nil; return }
            searching = true
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            answer = await SearchEngine.shared.answer(text)
            results = await SearchEngine.shared.search(text, limit: 90)
            searching = false
        }
    }

    private func goal(_ c: String) -> Goal? {
        let i = String(c.dropFirst(2))
        return switch c.prefix(2) { case "t/": .trophy(i); case "s/": .secret(i); case "l/": .place(i); case "c/": .completion(i); default: nil }
    }

    private func open(_ r: SearchResult) {
        switch r.variant {
        case .secret: nav.search.append(.secret(r.ref))
        case .trophy: nav.search.append(.trophy(r.ref))
        case .completion: nav.search.append(.completion(r.ref))
        case .code: nav.search.append(.codes)
        case .mission: nav.search.append(.missions)
        case .place: nav.open(.place(r.ref))
        }
    }
}

struct ResultRow: View {
    var result: SearchResult
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    private var concealed: Bool {
        if result.variant == .trophy, let t = content.trophyById[result.ref] { return !save.isDone("t/" + t.id) && !save.isSafe(chapter: t.minChapter, spoils: t.spoilsStory) }
        if result.variant == .mission, let m = content.pack?.missions.first(where: { $0.id == result.ref }) { return !save.isSafe(chapter: m.chapter, spoils: m.nameSpoils) }
        return false
    }

    var body: some View {
        let s = result.variant == .secret ? content.secretById[result.ref] : nil, t = content.trophyById[result.ref]
        HStack(spacing: 14) {
            Group {
                switch result.variant {
                case .place: if let l = content.placeById[result.ref] { Pin(name: Pins.name(l), height: 30) }
                case .secret: Image(systemName: s?.label(save).1 ?? "eye").foregroundStyle(Palette.coral)
                case .trophy: Image(systemName: "trophy.fill").foregroundStyle((t?.kind ?? .bronze).gradient)
                case .completion: Image(systemName: "chart.pie.fill").foregroundStyle(Palette.gold)
                case .code: Image(systemName: "lock.open.fill").foregroundStyle(Palette.gold)
                case .mission: Image(systemName: "book.closed.fill").foregroundStyle(Palette.lilac)
                }
            }
            .frame(width: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(concealed ? loc("Something from a part of the story you haven't played") : s?.visible(save) ?? result.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                let toDiscover = t.map { $0.hasHints && !save.isDone("t/" + $0.id) && save.level("t/" + $0.id) < 4 } ?? false
                if toDiscover, let t { Text(guide: t.subtleHint).font(.caption).foregroundStyle(Palette.muted).lineLimit(2).multilineTextAlignment(.leading) } else if !concealed, !result.detail.isEmpty { Text(guide: result.detail).font(.caption).foregroundStyle(Palette.muted).lineLimit(2).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

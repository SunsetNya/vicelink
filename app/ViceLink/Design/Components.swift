import SwiftUI

struct Pin: View {
    var name: String
    var height: CGFloat = 32
    var body: some View {
        if let i = Pins.imagen(name) {
            Image(uiImage: i).resizable().scaledToFit().frame(height: height)
        } else {
            Image(systemName: "mappin.circle.fill").font(.system(size: height * 0.8)).foregroundStyle(Palette.turquoise)
        }
    }
}

enum Pins {
    private static var cache: [String: UIImage] = [:]
    static let pinForKind: [String: String] = ["flamingo": "hidden-package", "card": "collectible-card", "scoop": "scoop-container", "waink": "waink-curiosity", "magazine": "magazine", "meditation": "waink-sculpture", "underwater": "treasure", "playlist": "playlist", "hoop": "basketball", "bret": "hunting", "stunt": "stunt-jump", "race": "race", "drone": "drone-race", "range": "shooting-range", "arcade": "arcade", "gang": "gang-operation", "bank": "bank", "smash": "smash-n-grab", "store": "convenience-store", "fence": "fence", "kittylab": "kitty-litter-lab", "loot": "yellow-loot-box", "doubloon": "treasure", "watch": "luxury-watch", "clothing": "clothing", "easteregg": "easter-egg", "other": "landmark", "package": "hidden-package", "meteorite": "meteorite", "treasure": "treasure", "bottle": "message-bottle", "bookswap": "book-swap", "mural": "mural", "streetart": "ahol-street-art", "vehicle": "standout-vehicle", "bridge": "under-the-bridge", "knife": "knife-flight", "basejump": "base-jump", "fishing": "fishing", "hunting": "hunting", "event": "random-event", "payday": "payday-loan", "safe": "safe", "towatm": "towable-atm", "weapon": "weapon-spawn", "safehouse": "safehouse", "shop": "clothing", "food": "bar", "hotel": "landmark", "transport": "public-transport", "civic": "police-station", "leisure": "gym", "nature": "landmark", "building": "landmark"]

    static func imagen(_ n: String) -> UIImage? {
        if let i = cache[n] { return i }
        guard let u = Bundle.main.url(forResource: n, withExtension: "webp", subdirectory: "pins"), let d = try? Data(contentsOf: u), let i = UIImage(data: d, scale: 2) else { return nil }
        cache[n] = i
        return i
    }

    static func name(_ l: Place) -> String { imagen(l.pin) != nil ? l.pin : pinForKind[l.k] ?? "landmark" }
}

struct OriginTag: View {
    var origin: Origin
    var date: Date?
    var body: some View {
        Label { Text(verbatim: [origin.short, date?.formatted(.relative(presentation: .named).locale(AppContext.locale))].compactMap { $0 }.joined(separator: " · ")) } icon: { Image(systemName: origin.symbol) }
            .font(.caption2.weight(.medium))
            .foregroundStyle(origin == .estimated ? Palette.gold : Palette.muted)
            .accessibilityLabel(origin.name)
    }
}

struct CertaintyTag: View {
    var certainty: Certainty
    var body: some View {
        Label(certainty.name, systemImage: certainty.symbol).font(.caption.weight(.semibold)).foregroundStyle(certainty.color)
    }
}

struct Block<C: View>: View {
    var title: String
    var symbol: String?
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let s = symbol { Image(systemName: s).foregroundStyle(Palette.coral) }
                Text(title)
            }
            .font(.blockTitle)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BulletList: View {
    var texts: [String]
    var symbol = "circle.fill"
    var color = Palette.muted
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(texts, id: \.self) { t in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: symbol).font(symbol == "circle.fill" ? .system(size: 5) : .footnote).foregroundStyle(color).frame(width: 14)
                    Text(guide: t).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct MeterBar: View {
    var value: Double
    var color = Palette.coral
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { g in
            Capsule().fill(.white.opacity(0.12)).overlay(alignment: .leading) {
                Capsule().fill(color).frame(width: value > 0 ? max(height, g.size.width * min(1, value)) : 0)
            }
        }
        .frame(height: height)
        .animation(.spring(duration: 0.7), value: value)
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

struct TrophyBadge: View {
    var metal: Metal
    var icon: URL?
    var earned: Bool
    var side: CGFloat = 46
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.28, style: .continuous).fill(earned ? AnyShapeStyle(metal.gradient) : AnyShapeStyle(.white.opacity(0.08)))
            if let u = icon {
                RemotePhoto(url: u, side: side * 3).saturation(earned ? 1 : 0).opacity(earned ? 1 : 0.55).clipShape(.rect(cornerRadius: side * 0.24, style: .continuous)).padding(side * 0.06)
            } else {
                Image(systemName: "trophy.fill").font(.system(size: side * 0.42)).foregroundStyle(earned ? AnyShapeStyle(Palette.backdrop.opacity(0.75)) : AnyShapeStyle(metal.gradient))
            }
        }
        .frame(width: side, height: side)
        .accessibilityLabel("\(metal.name), \(earned ? loc("earned") : loc("not earned"))")
    }
}

/// An internet image with a copy on the phone, so that anything seen once can be seen offline.
struct RemotePhoto: View {
    var url: URL?
    var side: CGFloat = 900
    @State private var imagen: UIImage?
    @State private var failure = false

    var body: some View {
        ZStack {
            if let i = imagen { Image(uiImage: i).resizable().scaledToFill() } else if failure {
                Image(systemName: "wifi.slash").foregroundStyle(Palette.muted).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.05))
            } else { Rectangle().fill(.white.opacity(0.05)) }
        }
        .task(id: url) {
            guard let u = url else { failure = true; return }
            failure = false
            if let i = await PhotoLoader.load(u, side: side) { withAnimation(.easeOut(duration: 0.2)) { imagen = i } } else if !Task.isCancelled { failure = true }
        }
    }
}

nonisolated enum PhotoLoader {
    @concurrent
    static func load(_ u: URL, side: CGFloat) async -> UIImage? {
        let f = file(u)
        if let d = try? Data(contentsOf: f), let i = UIImage(data: d) { return await i.byPreparingThumbnail(ofSize: meter(i, side)) ?? i }
        guard let (d, r) = try? await URLSession.shared.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200, let i = UIImage(data: d) else { return nil }
        try? d.write(to: f, options: .atomic)
        return await i.byPreparingThumbnail(ofSize: meter(i, side)) ?? i
    }

    private static func meter(_ i: UIImage, _ side: CGFloat) -> CGSize {
        let e = min(1, side / max(i.size.width, i.size.height))
        return CGSize(width: i.size.width * e, height: i.size.height * e)
    }

    static func file(_ u: URL) -> URL { AppFiles.photos.appending(path: u.absoluteString.map { $0.isLetter || $0.isNumber ? String($0) : "_" }.joined().suffix(120).description) }
    static func hasAny(_ u: URL) -> Bool { FileManager.default.fileExists(atPath: file(u).path) }
}

/// Lays the tags out over several lines.
struct FlowLayout: Layout {
    var gap: CGFloat = 8
    func sizeThatFits(proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) -> CGSize { arrangeViews(p.width ?? 320, s).1 }
    func placeSubviews(in b: CGRect, proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) {
        for (i, q) in arrangeViews(b.width, s).0.enumerated() { s[i].place(at: CGPoint(x: b.minX + q.x, y: b.minY + q.y), proposal: .init(width: min(b.width, s[i].sizeThatFits(.unspecified).width), height: nil)) }
    }
    private func arrangeViews(_ width: CGFloat, _ s: Subviews) -> ([CGPoint], CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, r: [CGPoint] = [], w: CGFloat = 0
        for v in s {
            let t = v.sizeThatFits(.unspecified), a = min(t.width, width)
            if x > 0, x + a > width { x = 0; y += row + gap; row = 0 }
            r.append(CGPoint(x: x, y: y))
            x += a + gap
            row = max(row, t.height)
            w = max(w, x - gap)
        }
        return (r, CGSize(width: w, height: y + row))
    }
}

struct Fact: View {
    var symbol: String
    var text: String
    var color = Palette.muted
    var body: some View {
        Label(text, systemImage: symbol).font(.footnote.weight(.medium)).foregroundStyle(color).padding(.horizontal, 11).padding(.vertical, 7).background(.white.opacity(0.07), in: .capsule)
    }
}

struct SourcesView: View {
    var sources: [Source]
    var doubts: [String] = []
    @State private var openQuestions = false
    var body: some View {
        DisclosureGroup(isExpanded: $openQuestions) {
            VStack(alignment: .leading, spacing: 10) {
                if !doubts.isEmpty { BulletList(texts: doubts, symbol: "questionmark.circle", color: Palette.gold).font(.footnote) }
                ForEach(sources, id: \.self) { f in if let u = URL(string: f.url) { Link(destination: u) { Label(f.title, systemImage: "arrow.up.right").font(.footnote).multilineTextAlignment(.leading) } } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
        } label: {
            Text(doubts.isEmpty ? loc("Sources (\(sources.count))") : loc("Sources and doubts (\(sources.count + doubts.count))")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
        }
        .tint(Palette.turquoise)
    }
}

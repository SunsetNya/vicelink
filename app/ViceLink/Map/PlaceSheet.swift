import SwiftUI
import Translation

struct PlaceSheet: View {
    var place: Place
    var isDestination: Bool
    var route: RoadRoute?
    var onRoute: () -> Void
    var onNext: () -> Void
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var close
    @State private var translate = false
    @State private var note = ""

    private var key: String { "l/" + place.id }
    private var isDone: Bool { save.isDone(key) }
    private var category: PlaceCategory? { content.categoryByKey[place.k] }
    private var trophies: [Trophy] { (content.trophiesByPlace[place.id] ?? []).compactMap { content.trophyById[$0] } }
    private var secrets: [Secret] { (content.secretsByPlace[place.id] ?? []).compactMap { content.secretById[$0] } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 14) {
                    Pin(name: Pins.name(place), height: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(place.n).font(.title3.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                        Text([place.t ?? category?.n, place.area.isEmpty ? nil : place.area].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button(loc("Favorite"), systemImage: save.data.favorites.contains(key) ? "bookmark.fill" : "bookmark") { save.data.favorites.formSymmetricDifference([key]) }.labelStyle(.iconOnly).buttonStyle(.glass)
                    Button(loc("Close"), systemImage: "xmark") { close() }.labelStyle(.iconOnly).buttonStyle(.glass)
                }
                HStack(spacing: 10) {
                    Button { withAnimation { save.toggle(key) } } label: {
                        Label(isDone ? loc("Found") : loc("I have it"), systemImage: isDone ? "checkmark.circle.fill" : "circle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(isDone ? Palette.turquoise.mix(with: .black, by: 0.35) : Palette.coral)
                    .sensoryFeedback(.success, trigger: isDone) { _, n in n }
                    Button { onRoute(); if !isDestination { close() } } label: { Label(isDestination ? route?.distanceText ?? loc("Your destination") : loc("Set destination"), systemImage: isDestination ? "flag.slash.fill" : "flag.fill").frame(maxWidth: .infinity) }.buttonStyle(.glass).accessibilityHint(isDestination ? loc("Removes the destination") : "")
                    Button(loc("Next nearest"), systemImage: "forward.fill", action: onNext).labelStyle(.iconOnly).buttonStyle(.glass)
                }
                .controlSize(.large)
                .font(.subheadline.weight(.semibold))
                if let d = place.d {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(d).fixedSize(horizontal: false, vertical: true)
                        if place.inEnglish { Button(loc("Translate"), systemImage: "translate") { translate = true }.font(.footnote.weight(.semibold)) }
                    }
                    .translationPresentation(isPresented: $translate, text: d)
                }
                if let u = place.photo { RemotePhoto(url: u).frame(maxWidth: .infinity).frame(height: 210).clipShape(.rect(cornerRadius: 20)).accessibilityLabel(loc("In-game picture of the place")) }
                FlowLayout {
                    if let m = save.mark(key) { OriginTag(origin: m.origin, date: m.date).padding(.horizontal, 11).padding(.vertical, 7).background(.white.opacity(0.07), in: .capsule) }
                    Fact(symbol: place.crossChecked ? "checkmark.seal.fill" : "person.2", text: place.crossChecked ? loc("Cross-checked position") : loc("Community position"), color: place.crossChecked ? Palette.turquoise : Palette.muted)
                    if category?.completion == true, !content.notCounted.contains(place.id) { Fact(symbol: "chart.pie", text: loc("Counts towards 100%")) }
                    if place.ultimateOnly { Fact(symbol: "crown", text: loc("Ultimate Edition only"), color: Palette.gold) }
                }
                if !trophies.isEmpty || !secrets.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(trophies) { t in link(t.name, loc("Trophy"), "trophy") { nav.open(.trophy(t.id)) } }
                        ForEach(secrets) { s in link(save.isDone("s/" + s.id) || save.level("s/" + s.id) >= 3 ? s.name : s.safeName, loc("Mystery"), "eye") { nav.open(.secret(s.id)) } }
                    }
                }
                if let r = place.r { Label(loc("In real life: \(r)"), systemImage: "globe.americas").font(.footnote).foregroundStyle(.secondary) }
                TextField(loc("Your note about this place"), text: $note, axis: .vertical).textFieldStyle(.plain).padding(14).background(.white.opacity(0.07), in: .rect(cornerRadius: 16))
                    .onAppear { note = save.data.notes[key] ?? "" }
                    .onChange(of: note) { save.data.notes[key] = note.isEmpty ? nil : note }
            }
            .padding(20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func link(_ t: String, _ c: String, _ s: String, _ f: @escaping () -> Void) -> some View {
        Button { close(); f() } label: {
            HStack(spacing: 12) {
                Image(systemName: s).foregroundStyle(Palette.coral).frame(width: 24)
                VStack(alignment: .leading) { Text(t).font(.subheadline.weight(.semibold)); Text(c).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
            .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
    }
}

struct NearbyView: View {
    var from: MapPoint
    var places: [Place]
    var onPick: (Place) -> Void
    @Environment(SaveGame.self) private var save

    var body: some View {
        let l = places.map { ($0, $0.point.meters(to: from)) }.sorted { $0.1 < $1.1 }.prefix(60)
        NavigationStack {
            List(Array(l), id: \.0.id) { x, d in
                Button { onPick(x) } label: {
                    HStack(spacing: 14) {
                        Pin(name: Pins.name(x), height: 34)
                        VStack(alignment: .leading) { Text(x.n).font(.subheadline.weight(.semibold)); Text(x.t ?? "").font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Text(d < 950 ? "\(Int(d)) m" : String(format: "%.1f km", d / 1000)).font(.datum).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .overlay { if l.isEmpty { ContentUnavailableView(loc("Nothing left in sight"), systemImage: "scope", description: Text(loc("Turn on more categories in the map filters."))) } }
            .navigationTitle(save.data.position == nil ? loc("Near the centre of the map") : loc("Near you"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct MarkerEditor: View {
    @State var marker: CustomMarker
    @Environment(SaveGame.self) private var save
    @Environment(\.dismiss) private var close
    private let colors = ["F3BE62", "FF6F75", "4CC7C4", "B7A3F0", "8FD694", "FFFFFF"]
    private var exists: Bool { save.data.markers.contains { $0.id == marker.id } }

    var body: some View {
        NavigationStack {
            Form {
                TextField(loc("Name"), text: $marker.name)
                TextField(loc("Note"), text: $marker.note, axis: .vertical).lineLimit(2...5)
                HStack {
                    ForEach(colors, id: \.self) { c in
                        Button { marker.color = c } label: { Circle().fill(Color(hex: c)).frame(width: 34, height: 34).overlay { if marker.color == c { Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.black) } } }.buttonStyle(.plain)
                        if c != colors.last { Spacer() }
                    }
                }
                if exists { Button(loc("Delete marker"), role: .destructive) { save.data.markers.removeAll { $0.id == marker.id }; close() } }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(exists ? loc("Your marker") : loc("New marker"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(loc("Save"), systemImage: "checkmark") {
                        if marker.name.isEmpty { marker.name = loc("Marker") }
                        if let i = save.data.markers.firstIndex(where: { $0.id == marker.id }) { save.data.markers[i] = marker } else { save.data.markers.append(marker) }
                        close()
                    }
                }
            }
        }
    }
}

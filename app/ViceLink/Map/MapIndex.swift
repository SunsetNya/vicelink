import SwiftUI

/// A list in the index: every place of one kind. It is turned on, turned off and toured like on the game's map.
struct MapList: Identifiable, Hashable {
    var id: String
    var name: String
    var pin: String
    var color: String
    var total: Int
    /// Things that are not collected (shops, stops…) have no found count.
    var isCounted: Bool
}

struct MapShelf: Identifiable, Hashable {
    var id: String
    var name: String
    var symbol: String
    var lists: [MapList]
}

extension Place {
    /// Kinds that mix different things (a gas station and a hair salon are both a "shop") are split by type.
    nonisolated static let mixedKinds: Set<String> = ["shop", "food", "transport", "other", "fence", "leisure"]
    nonisolated var list: String { Self.mixedKinds.contains(k) ? k + ":" + (ty ?? "") : k }
}

/// The map index, with the same sections as the game's bar plus three of our own.
enum PlaceIndex {
    private static var order: [(id: String, name: String, symbol: String)] { [
        ("mysteries", loc("Mysteries"), "eye"), ("collection", loc("Collectibles"), "square.stack"), ("heists", loc("Robberies"), "dollarsign.circle"),
        ("activities", loc("Activities"), "dumbbell"), ("stunts", loc("Stunts"), "figure.fall"), ("vehicles", loc("Vehicles"), "car"),
        ("weapons", loc("Weapons"), "scope"), ("shops", loc("Shops"), "tshirt"), ("food", loc("Food and drinks"), "fork.knife"), ("places", loc("Places"), "building.2"),
    ] }
    private static let byVariant: [String: String] = [
        "easteregg": "mysteries", "treasure": "mysteries", "underwater": "mysteries", "bottle": "mysteries", "meteorite": "mysteries", "event": "mysteries",
        "bank": "heists", "smash": "heists", "store": "heists", "safe": "heists", "gang": "heists", "kittylab": "heists", "towatm": "heists", "payday": "heists", "fence": "heists",
        "race": "activities", "drone": "activities", "range": "activities", "arcade": "activities", "hoop": "activities", "bret": "activities", "fishing": "activities", "hunting": "activities", "meditation": "activities", "leisure": "activities",
        "stunt": "stunts", "bridge": "stunts", "knife": "stunts", "basejump": "stunts",
        "vehicle": "vehicles", "transport": "vehicles", "weapon": "weapons", "shop": "shops", "food": "food",
        "safehouse": "places", "hotel": "places", "civic": "places", "nature": "places", "building": "places", "other": "places",
    ]
    private static let byList: [String: String] = [
        "other:Vice City Portal": "mysteries", "other:Shipwreck": "mysteries", "other:Animal Spawn": "activities",
        "fence:Pay 'n' Spray": "vehicles", "shop:Gas station": "vehicles", "shop:EV charger": "vehicles", "shop:Mod shop": "vehicles", "shop:Vehicle rental": "vehicles", "shop:Car wash": "vehicles",
        "other:Car Dealership": "vehicles", "other:Car Meet": "vehicles", "other:Wyman Car": "vehicles",
        "shop:Ammu-Nation": "weapons", "other:Armor Spawn": "weapons", "other:Clothing Souvenir": "shops", "other:Clothing Sportswear": "shops",
    ]
    private static var names: [String: String] { [
        "shop:": loc("Other shops and services"), "food:": loc("Other venues"), "transport:": loc("Other transport"), "fence:": loc("Other fences"), "leisure:": loc("Leisure and sport"),
        "shop:ATM": loc("ATMs"), "shop:EV charger": loc("EV chargers"), "shop:Clothes shop": loc("Clothing stores"), "shop:Gas station": loc("Gas stations"), "shop:Hair salon": loc("Hair salons"), "shop:Shoe shop": loc("Shoe stores"), "shop:Mod shop": loc("Custom shops"), "shop:Tattoo parlour": loc("Tattoo parlors"), "shop:Vehicle rental": loc("Vehicle rentals"), "shop:Car wash": loc("Car washes"), "shop:Phone Store": loc("Phone stores"),
        "food:Bar": loc("Bars"), "food:Café and takeout": loc("Cafés and fast food"), "food:Cafe Takeout": loc("Cafés with takeaway"), "food:Nightclub": loc("Nightclubs"),
        "transport:Bus stop": loc("Bus stops"), "transport:Helipad": loc("Helipads"), "transport:Parking Garage": loc("Parking lots"), "transport:Station": loc("Stations"), "transport:Marina": loc("Marinas"), "transport:Airport": loc("Airports"), "transport:Ferry": loc("Ferries"),
        "other:Side Mission": loc("Side missions"), "other:Wyman Car": loc("Wyman cars"), "other:Vice City Portal": loc("Vice City portals"), "other:Animal Spawn": loc("Animal spawns"), "other:Car Dealership": loc("Dealerships"), "other:Car Meet": loc("Car meets"), "other:Shipwreck": loc("Shipwrecks"), "other:Armor Spawn": loc("Armor spawns"),
        "fence:Fence": loc("Fences"), "leisure:Gym": loc("Gyms"), "leisure:Cinema": loc("Cinemas"),
    ] }

    static func build(_ places: [Place], _ categories: [PlaceCategory]) -> [MapShelf] {
        let cat = Dictionary(categories.map { ($0.k, $0) }, uniquingKeysWith: { a, _ in a })
        var account: [String: Int] = [:], sample: [String: Place] = [:]
        for l in places { let i = l.list; account[i, default: 0] += 1; if sample[i] == nil { sample[i] = l } }
        var r: [String: [MapList]] = [:]
        for (i, l) in sample {
            let c = cat[l.k], countingKinds = PlaceCategory.optional.contains(c?.g ?? "") || l.k == "easteregg"
            r[byList[i] ?? byVariant[l.k] ?? "collection", default: []].append(.init(id: i, name: names[i] ?? (Place.mixedKinds.contains(l.k) ? l.t : nil) ?? c?.n ?? i, pin: Place.mixedKinds.contains(l.k) ? Pins.name(l) : Pins.pinForKind[l.k] ?? Pins.name(l), color: c?.color ?? "#ffffff", total: account[i] ?? 0, isCounted: countingKinds))
        }
        // Within each section, the lists that can be completed come first.
        return order.compactMap { o in r[o.id].map { MapShelf(id: o.id, name: o.name, symbol: o.symbol, lists: $0.sorted { a, b in a.isCounted != b.isCounted ? a.isCounted : a.name.localizedStandardCompare(b.name) == .orderedAscending }) } }
    }
}

/// Finds the nearest place without checking all eleven thousand: the map is split into squares of 16 units (512 m).
nonisolated struct PointGrid: Sendable {
    private var cells: [Int: [Int32]] = [:]
    private var points: [MapPoint] = []
    static let side = 16.0
    private static func cellKey(_ x: Double, _ y: Double) -> Int { Int((x / side).rounded(.down)) * 1000 + Int((y / side).rounded(.down)) }

    init(_ p: [MapPoint] = []) {
        points = p
        for (i, q) in p.enumerated() { cells[Self.cellKey(q.x, q.y), default: []].append(Int32(i)) }
    }

    func nearest(to p: MapPoint, radius: Double, accepts: (Int) -> Bool = { _ in true }) -> (index: Int, distance: Double)? {
        let n = Int((radius / Self.side).rounded(.up))
        var best: (index: Int, distance: Double)?
        for a in -n...n {
            for b in -n...n {
                for i in cells[Self.cellKey(p.x + Double(a) * Self.side, p.y + Double(b) * Self.side)] ?? [] {
                    let q = points[Int(i)], d = hypot(q.x - p.x, q.y - p.y)
                    if d <= radius, d < best?.distance ?? .infinity, accepts(Int(i)) { best = (Int(i), d) }
                }
            }
        }
        return best
    }
}

/// The category bar, always in sight on the left edge.
struct IndexBar: View {
    var shelves: [MapShelf]
    @Binding var openQuestions: String?
    var visibleIDs: Set<String>

    var body: some View {
        ViewThatFits(in: .vertical) {
            column
            ScrollView(showsIndicators: false) { column }
        }
        .frame(width: 48)
        .glassEffect(.map, in: .rect(cornerRadius: 24))
        .sensoryFeedback(.selection, trigger: openQuestions)
    }

    private var column: some View {
        VStack(spacing: 0) {
            icon("goals", loc("Your goals"), "location.north.fill", false)
            ForEach(shelves) { e in icon(e.id, e.name, e.symbol, e.lists.contains { visibleIDs.contains($0.id) }) }
            icon("display", loc("Display"), "slider.horizontal.3", false)
        }
        .padding(.vertical, 6)
    }

    private func icon(_ i: String, _ n: String, _ s: String, _ marked: Bool) -> some View {
        Button { withAnimation(.spring(duration: 0.32)) { openQuestions = openQuestions == i ? nil : i } } label: {
            Image(systemName: s).font(.system(size: 17, weight: .semibold)).foregroundStyle(openQuestions == i ? Palette.backdrop : .white)
                .frame(width: 36, height: 34)
                .background { if openQuestions == i { RoundedRectangle(cornerRadius: 11).fill(.white) } }
                .frame(width: 48, height: 37)
                .overlay(alignment: .leading) { if marked { Capsule().fill(Palette.coral).frame(width: 3, height: 20).padding(.leading, 2) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(n)
        .accessibilityAddTraits(openQuestions == i ? .isSelected : [])
    }
}

/// The lists in a section. Tapping one tours it; the eye only shows or hides it.
struct IndexPanel: View {
    var shelf: MapShelf
    var doneKeys: [String: Int]
    var touring: String?
    var onTour: (MapList) -> Void
    @Environment(SaveGame.self) private var save

    var body: some View {
        let keys = Set(shelf.lists.map(\.id)), every = keys.isSubset(of: save.data.settings.visibleKinds)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(shelf.name).font(.blockTitle).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Button(every ? loc("Hide") : loc("Show all")) { if every { save.data.settings.visibleKinds.subtract(keys) } else { save.data.settings.visibleKinds.formUnion(keys) } }.font(.footnote.weight(.semibold)).foregroundStyle(Palette.coral).buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 0) { ForEach(shelf.lists) { row($0) } }.padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func row(_ l: MapList) -> some View {
        let goAction = save.data.settings.visibleKinds.contains(l.id), n = doneKeys[l.id] ?? 0
        return HStack(spacing: 0) {
            Button { onTour(l) } label: {
                HStack(spacing: 12) {
                    Pin(name: l.pin, height: 30).saturation(goAction ? 1 : 0).opacity(goAction ? 1 : 0.6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).lineLimit(2)
                        Text(l.isCounted ? loc("\(n) of \(l.total)") : "\(l.total)").font(.caption.monospacedDigit()).foregroundStyle(l.isCounted && n == l.total ? Palette.turquoise : Palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(loc("Goes to the nearest one you are missing"))
            Button(goAction ? loc("Hide \(l.name)") : loc("Show \(l.name)"), systemImage: goAction ? "eye.fill" : "eye.slash") { save.data.settings.visibleKinds.formSymmetricDifference([l.id]) }
                .labelStyle(.iconOnly).font(.footnote).foregroundStyle(goAction ? Palette.coral : Palette.muted).frame(width: 46, height: 46).contentShape(.rect).buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.vertical, 4)
        .background { if touring == l.id { RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.13)).padding(.horizontal, 6) } }
    }
}

/// How the map looks: what it shows, and day or night.
struct DisplayPanel: View {
    @Binding var mode: MapScreen.MapMode
    @Environment(SaveGame.self) private var save

    private enum MapLight: Hashable { case clock, day, night }
    private var light: Binding<MapLight> {
        Binding {
            let a = save.data.settings
            return a.mapFollowsClock ? .clock : a.dayMap ? .day : .night
        } set: { l in
            save.data.settings.mapFollowsClock = l == .clock
            if l != .clock { save.data.settings.dayMap = l == .day }
        }
    }

    var body: some View {
        @Bindable var p = save
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(loc("Display")).font(.blockTitle)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(MapScreen.MapMode.allCases) { m in
                        Button { withAnimation { mode = m } } label: { HStack { Text(m.shown).font(.subheadline.weight(.semibold)); Spacer(); if mode == m { Image(systemName: "checkmark").foregroundStyle(Palette.coral) } }.padding(.vertical, 9).contentShape(.rect) }.buttonStyle(.plain).accessibilityAddTraits(mode == m ? .isSelected : [])
                    }
                }
                Picker(loc("Map light"), selection: light) { Text(loc("Clock")).tag(MapLight.clock); Text(loc("Day")).tag(MapLight.day); Text(loc("Night")).tag(MapLight.night) }.pickerStyle(.segmented)
                if save.data.settings.mapFollowsClock, !save.data.clock.isSet { Text(loc("Set the in-game time in Today and the map will change with it.")).font(.caption).foregroundStyle(Palette.muted) }
                VStack(spacing: 14) {
                    Toggle(loc("Hide what I already have"), isOn: $p.data.settings.hideDone)
                    Toggle(loc("I have the Ultimate Edition"), isOn: $p.data.settings.ultimateEdition)
                }
                .font(.subheadline)
                .tint(Palette.coral)
                Link(loc("Map: Open GTA 6 Map and GTADB, CC BY 4.0"), destination: URL(string: "https://github.com/fbritoferreira/gta6")!).font(.caption).foregroundStyle(Palette.muted)
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

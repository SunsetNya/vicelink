import SwiftUI

/// The game's map on the phone: reticle in the centre, categories on the left, the place on a sign below and the same four actions.
struct MapScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @Environment(\.verticalSizeClass) private var height

    @State private var scene = MapScene()
    @State private var order: MapCommand?
    @State private var commandStamp = 0
    @State private var is3D = ProcessInfo.processInfo.arguments.contains("-3d")
    @State private var centerPanel = LeonidaMap.start
    @State private var zoom = 4.6
    @State private var area: (neighborhood: String, district: String?)?
    /// The icon under the reticle.
    @State private var underReticle: Place?
    @State private var sheetItem: Place?
    @State private var selectedArea: Secret?
    @State private var longPressPoint: MapPoint?
    @State private var customMarker: CustomMarker?
    @State private var openQuestions: String?
    @State private var mode = MapMode.filters
    /// The list being toured with the arrows.
    @State private var touring: MapList?
    @State private var route: RoadRoute?
    @State private var nearby = false
    @State private var text = ""
    @State private var results: [SearchResult] = []
    @FocusState private var typing: Bool

    enum MapMode: String, CaseIterable, Identifiable {
        case filters = "What I pick in the lists", platinum = "Only what counts for the platinum", completion = "Only what counts for 100%"
        var id: String { rawValue }
    }

    private var isLandscape: Bool { height == .compact }
    /// Width of the control column with the iPhone in landscape.
    private static let column: CGFloat = 316
    private var day: Bool {
        guard save.data.settings.mapFollowsClock, save.data.clock.isSet else { return save.data.settings.dayMap && !save.data.settings.mapFollowsClock }
        return !SkyView.isNight(save.data.clock.minute(day: save.data.settings.minutesPerDay ?? content.pack?.realMinutesPerDay ?? LeonidaClock.standardDay))
    }

    var body: some View {
        GeometryReader { g in
            LeonidaMap(day: day, is3D: is3D, scene: scene, order: order, commandStamp: commandStamp, margin: margin(g), onMapTap: handleTap, onSnap: snap) { c, z in
                centerPanel = c
                zoom = z
                area = content.area(c)
            }
            .ignoresSafeArea()
            .overlay(alignment: .top) { topPanel.padding(.horizontal, 12).padding(.top, 6) }
            .overlay(alignment: .leading) { leftPanel(g).padding(.leading, 12) }
            .overlay(alignment: .bottom) { bottomPanel.padding(.horizontal, 12).padding(.bottom, isLandscape ? 6 : 12) }
        }
        // The search keyboard must not move the map.
        .ignoresSafeArea(.keyboard)
        .task(id: fingerprint) { rebuild() }
        .task(id: Trip(me: save.data.position, a: save.data.destination?.point)) { await traceRoute() }
        .onChange(of: nav.focus, initial: true) { _, f in if let f { focusOn(f) } }
        .sheet(isPresented: $nearby) { NearbyView(from: save.data.position ?? centerPanel, places: scene.marks.filter { !$0.isDone }.map(\.place)) { go($0) }.presentationDetents([.medium, .large]) }
        .sheet(item: $sheetItem) { l in
            PlaceSheet(place: l, isDestination: save.data.destination?.place == l.id, route: save.data.destination?.place == l.id ? route : nil) { pin(l.point, l.n, l.id) } onNext: { sheetItem = nil; next(after: l) }
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $selectedArea) { s in NavigationStack { SecretDetail(id: s.id, surprise: true) }.presentationDetents([.medium, .large]) }
        .sheet(item: $customMarker) { m in MarkerEditor(marker: m).presentationDetents([.medium]) }
        .confirmationDialog(loc("This spot"), isPresented: Binding(get: { longPressPoint != nil }, set: { if !$0 { longPressPoint = nil } }), titleVisibility: .hidden, presenting: longPressPoint) { p in
            Button(loc("Set destination")) { pin(p, content.area(p)?.neighborhood ?? loc("Point on the map"), nil) }
            Button(loc("I'm here")) { save.data.position = p }
            Button(loc("Add marker")) { customMarker = CustomMarker(name: "", note: "", color: "F3BE62", point: p) }
        }
    }

    /// The reticle sits in the centre of what the controls do not cover.
    private func margin(_ g: GeometryProxy) -> UIEdgeInsets {
        let s = g.safeAreaInsets
        return isLandscape ? UIEdgeInsets(top: s.top + 8, left: s.leading + 64, bottom: s.bottom + 8, right: s.trailing + Self.column + 12) : UIEdgeInsets(top: s.top + 62, left: 0, bottom: s.bottom + 150, right: 0)
    }

    // MARK: top

    private var topPanel: some View {
        VStack(spacing: 10) {
            if let f = nav.focus, let v = f.goBack {
                HStack(spacing: 10) {
                    Button { nav.returnFromMap(); clearRoute() } label: { Label(v == .today ? loc("Back to Today") : loc("Back to the guide"), systemImage: "chevron.left").font(.subheadline.weight(.semibold)).padding(.horizontal, 4) }.buttonStyle(.glassProminent).tint(Palette.coral)
                    if !f.title.isEmpty { Text(f.title).font(.subheadline.weight(.semibold)).lineLimit(1).padding(.horizontal, 14).padding(.vertical, 9).glassEffect(.map) }
                    Spacer(minLength: 0)
                    Button(loc("Show the whole map"), systemImage: "xmark") { nav.focus = nil; clearRoute(); rebuild() }.labelStyle(.iconOnly).buttonStyle(.glass)
                }
            } else {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(loc("Search Leonida"), text: $text).focused($typing).submitLabel(.search).autocorrectionDisabled()
                    if !text.isEmpty { Button(loc("Clear"), systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 16)
                .frame(height: 46)
                .glassEffect(.map.interactive())
            }
            if typing, !results.isEmpty { resultList }
        }
        .frame(maxWidth: isLandscape ? Self.column : .infinity)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .task(id: text) {
            guard text.count > 1 else { results = []; return }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            results = await SearchEngine.shared.search(text, only: [.place, .secret], limit: 25)
        }
        .onChange(of: typing) { _, e in if e { withAnimation { openQuestions = nil } } }
    }

    private var resultList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(results) { r in Button { choose(r) } label: { ResultRow(result: r).padding(.vertical, 9).padding(.horizontal, 16) }.buttonStyle(.plain) }
            }
            .padding(.vertical, 8)
        }
        .frame(maxHeight: 320)
        .fixedSize(horizontal: false, vertical: true)
        .glassEffect(.map, in: .rect(cornerRadius: 24))
    }

    // MARK: index

    @ViewBuilder private func leftPanel(_ g: GeometryProxy) -> some View {
        if !typing {
            // With a card at the bottom the sign moves up: the bar gets shorter so it does not end up underneath.
            let footerHeight: CGFloat = isLandscape ? 0 : underReticle != nil || save.data.destination != nil || !scene.stops.isEmpty ? 206 : 150, available = g.size.height - (isLandscape ? 24 : footerHeight + 64)
            HStack(alignment: .top, spacing: 8) {
                IndexBar(shelves: content.index, openQuestions: $openQuestions, visibleIDs: save.data.settings.visibleKinds)
                if let a = openQuestions {
                    panel(a)
                        .frame(width: min(300, g.size.width - 84))
                        .frame(maxHeight: available)
                        .fixedSize(horizontal: false, vertical: true)
                        .glassEffect(.map, in: .rect(cornerRadius: 24))
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .frame(maxHeight: available)
            .padding(.top, isLandscape ? 0 : 58)
            .padding(.bottom, footerHeight)
        }
    }

    @ViewBuilder private func panel(_ a: String) -> some View {
        if a == "display" { DisplayPanel(mode: $mode) } else if a == "goals" { goalsPanel } else if let e = content.index.first(where: { $0.id == a }) {
            IndexPanel(shelf: e, doneKeys: doneByList, touring: touring?.id, onTour: tour)
        }
    }

    private var doneByList: [String: Int] {
        var r: [String: Int] = [:]
        for k in save.data.marks.keys where k.hasPrefix("l/") { if let l = content.placeById[String(k.dropFirst(2))] { r[l.list, default: 0] += 1 } }
        return r
    }

    private var goalsPanel: some View {
        let r = Overview(c: content, p: save, psn: psn), activeGoals = save.data.activeGoals.filter { !spots($0.goal).isEmpty }
        let favorites = save.data.favorites.filter { $0.hasPrefix("l/") }.compactMap { content.placeById[String($0.dropFirst(2))] }.sorted { $0.n < $1.n }
        return ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(loc("Your goals")).font(.blockTitle).padding(.bottom, 6)
                if let d = save.data.destination { goal(loc("Destination"), d.name, "flag.fill", Palette.route) { sendCommand(.go(d.point, zoom: 8.6)) } }
                if let p = save.data.position { goal(loc("You are here"), content.area(p)?.neighborhood ?? loc("Your position"), "location.north.fill", .white) { sendCommand(.go(p, zoom: 8.6)) } }
                ForEach(activeGoals) { a in goal(r.title(a.goal), loc("Active goal"), "gamecontroller.fill", Palette.coral) { nav.showOnMap(r.title(a.goal), spots(a.goal)) } }
                ForEach(save.data.markers) { m in goal(m.name, m.note.isEmpty ? loc("Your marker") : m.note, "mappin.circle.fill", Color(hex: m.color)) { sendCommand(.go(m.point, zoom: 8.6)) } }
                ForEach(favorites) { l in goal(l.n, l.area, "bookmark.fill", Palette.gold) { go(l) } }
                if activeGoals.isEmpty, save.data.destination == nil, save.data.markers.isEmpty, favorites.isEmpty { Text(loc("Your destination, what you are following, your markers and your favorites will show up here.")).font(.footnote).foregroundStyle(Palette.muted).padding(.vertical, 6) }
                Button { closePanel(); nearby = true } label: { Label(loc("What I'm missing nearby"), systemImage: "scope").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity) }.buttonStyle(.glass).padding(.top, 8)
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func goal(_ t: String, _ d: String, _ s: String, _ c: Color, _ f: @escaping () -> Void) -> some View {
        Button { closePanel(); f() } label: {
            HStack(spacing: 12) {
                Image(systemName: s).foregroundStyle(c).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) { Text(t).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text(d).font(.caption).foregroundStyle(Palette.muted).lineLimit(1) }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 7)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func spots(_ o: Goal) -> [Spot] { Walkthrough.steps(o, content, save).compactMap(\.spot) }
    private func closePanel() { if openQuestions != nil { withAnimation(.spring(duration: 0.3)) { openQuestions = nil } } }

    // MARK: bottom

    private var bottomPanel: some View {
        VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                if openQuestions == nil { sign }
                Spacer(minLength: 0)
                controls
            }
            if let l = underReticle { card(l) } else if let d = save.data.destination { destinationStrip(d) } else if !scene.stops.isEmpty { planStrip }
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button { save.data.position = currentPoint } label: { Label(loc("I'm here"), systemImage: "location.north.fill").frame(maxWidth: .infinity).frame(height: 46) }.buttonStyle(.plain).glassEffect(.map.interactive()).sensoryFeedback(.success, trigger: save.data.position)
                    Button { if atDestination { removeDestination() } else { pin(currentPoint, underReticle?.n ?? area?.neighborhood ?? loc("Point on the map"), underReticle?.id) } } label: { Label(atDestination ? loc("Remove destination") : loc("Set destination"), systemImage: atDestination ? "flag.slash.fill" : "flag.fill").foregroundStyle(Palette.backdrop).frame(maxWidth: .infinity).frame(height: 46) }.buttonStyle(.plain).glassEffect(.regular.tint(Palette.route).interactive()).sensoryFeedback(.impact(weight: .medium), trigger: save.data.destination)
                }
                .font(.subheadline.weight(.bold))
            }
        }
        .frame(maxWidth: isLandscape ? Self.column : .infinity)
        .frame(maxWidth: .infinity, alignment: isLandscape ? .trailing : .center)
        .animation(.spring(duration: 0.3), value: underReticle?.id)
        .animation(.spring(duration: 0.3), value: save.data.destination)
    }

    /// The game's green road sign, with the name of the area under the reticle.
    @ViewBuilder private var sign: some View {
        if let z = area, zoom > 5.6 {
            VStack(alignment: .leading, spacing: 0) {
                Text(z.neighborhood).font(.subheadline.weight(.semibold)).lineLimit(1)
                if let d = z.district { Text(d).font(.caption2.weight(.medium)).opacity(0.8).lineLimit(1) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Palette.sign, in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.75), lineWidth: 1).padding(2.5) }
            .accessibilityElement(children: .combine)
        }
    }

    private var controls: some View {
        // In landscape there is no height for the column: the same buttons go in a row.
        let box = isLandscape ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 10))
        return GlassEffectContainer(spacing: 8) {
            box {
                Button { is3D.toggle() } label: { Text(is3D ? "2D" : "3D").font(.system(size: 15, weight: .heavy).width(.expanded)).frame(width: 46, height: 46) }.buttonStyle(.plain).glassEffect(.map.interactive(), in: .circle).accessibilityLabel(is3D ? loc("2D view") : loc("3D view"))
                mapButton(loc("Add marker"), "mappin.and.ellipse") { customMarker = CustomMarker(name: underReticle?.n ?? "", note: "", color: "F3BE62", point: currentPoint) }
                if let p = save.data.position { mapButton(loc("Recenter"), "location") { sendCommand(.go(p, zoom: 8.6)) } }
            }
        }
        .sensoryFeedback(.selection, trigger: is3D)
    }

    private func mapButton(_ t: String, _ s: String, _ f: @escaping () -> Void) -> some View {
        Button(t, systemImage: s, action: f).labelStyle(.iconOnly).font(.system(size: 18, weight: .semibold)).frame(width: 46, height: 46).contentShape(.circle).buttonStyle(.plain).glassEffect(.map.interactive(), in: .circle)
    }

    /// The short card of the snapped icon. The arrows jump to the next one on its list.
    private func card(_ l: Place) -> some View {
        let h = save.isDone("l/" + l.id), c = content.categoryByKey[l.k]
        return HStack(spacing: 12) {
            Button { sheetItem = l } label: {
                HStack(spacing: 12) {
                    Pin(name: Pins.name(l), height: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.n).font(.subheadline.weight(.bold)).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            if h { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.turquoise) }
                            Text([l.t ?? c?.n, save.data.position.map { distance($0.meters(to: l.point)) }].compactMap { $0 }.joined(separator: " · ")).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .font(.caption)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up").font(.caption.bold()).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(loc("Opens its details"))
            Divider().frame(height: 30)
            Button(loc("Next on the list"), systemImage: "forward.fill") { next(after: l) }.labelStyle(.iconOnly).frame(width: 40, height: 44).contentShape(.rect).buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .glassEffect(.map, in: .rect(cornerRadius: 24))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func destinationStrip(_ d: MapDestination) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "flag.fill").foregroundStyle(Palette.route)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.name).font(.subheadline.weight(.bold)).lineLimit(1)
                Text(route.map { loc("\($0.distanceText) · \(max(1, Int($0.seconds / 60))) min") } ?? (save.data.position == nil ? loc("Tap \"I'm here\" to see the way") : loc("Working out the way"))).font(.caption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Button(loc("I've arrived")) { save.data.position = d.point; removeDestination() }.font(.footnote.weight(.bold)).buttonStyle(.glass)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .glassEffect(.map, in: .rect(cornerRadius: 24))
        .contentShape(.rect)
        .onTapGesture { sendCommand(.fit([save.data.position, d.point].compactMap { $0 })) }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var planStrip: some View {
        HStack(spacing: 12) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill").foregroundStyle(Palette.route)
            Text([loc("\(scene.stops.count) stops"), route.map { loc("\($0.distanceText) · \(max(1, Int($0.seconds / 60))) min") }].compactMap { $0 }.joined(separator: " · ")).font(.datum)
            Spacer(minLength: 0)
            Button(loc("Remove route"), systemImage: "xmark") { clearRoute() }.labelStyle(.iconOnly).buttonStyle(.glass)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .glassEffect(.map, in: .rect(cornerRadius: 24))
    }

    private func distance(_ m: Double) -> String { m < 950 ? "\(Int((m / 10).rounded()) * 10) m" : (m / 1000).formatted(.number.precision(.fractionLength(1)).locale(AppContext.locale)) + " km" }

    // MARK: what is shown

    private struct Fingerprint: Equatable { var r: Int; var m: [String: Mark]; var a: AppSettings; var p: [String: Int]; var mode: MapMode; var focus: MapFocus?; var pos: MapPoint?; var pr: [CustomMarker]; var des: MapDestination? }
    private var fingerprint: Fingerprint { .init(r: content.revision, m: save.data.marks, a: save.data.settings, p: save.data.hints, mode: mode, focus: nav.focus, pos: save.data.position, pr: save.data.markers, des: save.data.destination) }
    private struct Trip: Equatable { var me: MapPoint?; var a: MapPoint? }

    private func rebuild() {
        guard content.ready else { return }
        let a = save.data.settings, focus = nav.focus
        var kinds = a.visibleKinds
        switch mode {
        case .filters: break
        case .platinum: kinds = Set(content.trophies.filter { !psn.earnedIDs.contains($0.id) && !save.isDone("t/" + $0.id) }.flatMap(\.mapKinds))
        case .completion: kinds = Set(content.completion.flatMap(\.mapKinds))
        }
        let fromFocus = Set(focus?.spots.compactMap(\.loc) ?? [])
        if let f = focus { kinds = f.kinds }
        var marks: [MapScene.Mark] = [], areas: [MapScene.Zone] = [], already = Set<String>()
        for l in content.places where fromFocus.contains(l.id) || kinds.contains(l.k) || (Place.mixedKinds.contains(l.k) && kinds.contains(l.list)) {
            if l.ultimateOnly, !a.ultimateEdition, !fromFocus.contains(l.id) { continue }
            // When looking for what a goal is missing, anything the game does not count is noise.
            if mode == .completion || focus?.kinds.isEmpty == false, content.notCounted.contains(l.id), !fromFocus.contains(l.id) { continue }
            let h = save.isDone("l/" + l.id)
            if h, a.hideDone, !fromFocus.contains(l.id) { continue }
            // A secret that has not been uncovered is shown as an area: the exact point is help level 3.
            if !h, let s = hiddenSecret(l) {
                if already.insert(s.id).inserted { areas.append(.init(id: s.id, centerPanel: Self.blur(l.point, s.id), radius: 9)) }
                continue
            }
            marks.append(.init(place: l, isDone: h, color: content.categoryByKey[l.k]?.color ?? "#ffffff"))
        }
        if marks != scene.marks || areas != scene.areas {
            scene.marks = marks
            scene.areas = areas
            scene.stamp += 1
        }
        scene.ownMarkers = save.data.markers
        scene.me = save.data.position
        scene.destination = save.data.destination?.point
    }

    private func hiddenSecret(_ l: Place) -> Secret? {
        guard ["easteregg", "other", "event"].contains(l.k), let i = content.secretsByPlace[l.id]?.first, let s = content.secretById[i] else { return nil }
        return save.level("s/" + i) >= 3 || save.isDone("s/" + i) ? nil : s
    }

    /// Moves the centre of the area always the same way for each secret, without ever leaving it outside the circle.
    static func blur(_ p: MapPoint, _ id: String) -> MapPoint {
        let h = id.unicodeScalars.reduce(UInt64(5381)) { ($0 << 5) &+ $0 &+ UInt64($1.value) }
        let a = Double(h % 360) * .pi / 180, d = 2.5 + Double(h / 360 % 40) / 10
        return MapPoint(x: p.x + cos(a) * d, y: p.y + sin(a) * d)
    }

    private func focusOn(_ f: MapFocus) {
        rebuild()
        openQuestions = nil
        let p = f.spots.compactMap { content.point(for: $0) }
        if f.routed, !p.isEmpty {
            save.data.destination = nil
            scene.stops = p
            let every = [save.data.position].compactMap { $0 } + p
            Task { if let r = await Gps.shared.route(through: every) { route = r; scene.route = r.points } }
            sendCommand(.fit(every))
        } else if p.count == 1 {
            if let l = f.spots.first?.loc.flatMap({ content.placeById[$0] }), hiddenSecret(l) == nil { go(l) } else {
                scene.selected = p[0]
                scene.selectedPin = "landmark"
                sendCommand(.go(p[0], zoom: 8.8))
            }
        } else if !p.isEmpty { sendCommand(.fit(p)) } else if !f.kinds.isEmpty, let l = content.places.filter({ f.kinds.contains($0.k) && !save.isDone("l/" + $0.id) }).min(by: { $0.point.meters(to: save.data.position ?? centerPanel) < $1.point.meters(to: save.data.position ?? centerPanel) }) {
            // A whole category: it starts with the nearest one still missing.
            sendCommand(.go(l.point, zoom: 7.6))
        }
    }

    // MARK: actions

    private var currentPoint: MapPoint { underReticle?.point ?? centerPanel }
    private var atDestination: Bool { save.data.destination.map { $0.point.meters(to: currentPoint) < 60 } ?? false }

    private func sendCommand(_ o: MapCommand) { order = o; commandStamp += 1 }

    private func snap(_ i: String?) {
        underReticle = i.flatMap { content.placeById[$0] }
        if let l = underReticle { scene.selected = l.point; scene.selectedPin = Pins.name(l) } else if nav.focus == nil { scene.selected = nil }
    }

    private func handleTap(_ t: LeonidaMap.MapTap) {
        typing = false
        closePanel()
        switch t {
        case .place(let i): if let l = content.placeById[i] { if underReticle?.id == i { sheetItem = l } else { go(l, zoom: zoom) } }
        case .area(let i): selectedArea = content.secretById[i]
        case .own(let i): customMarker = save.data.markers.first { $0.id == i }
        case .destination: if let d = save.data.destination { sendCommand(.go(d.point, zoom: zoom)) }
        case .emptyState: break
        case .length(let p): longPressPoint = p
        }
    }

    /// Takes the reticle to a place. On arrival it snaps and its card appears.
    private func go(_ l: Place, zoom z: Double = 8.6) {
        nearby = false
        if !scene.marks.contains(where: { $0.place.id == l.id }), nav.focus == nil { save.data.settings.visibleKinds.insert(l.list) }
        sendCommand(.go(l.point, zoom: max(z, 7.6)))
    }

    private func choose(_ r: SearchResult) {
        typing = false
        text = ""
        if r.variant == .secret { selectedArea = content.secretById[r.ref] } else if let l = content.placeById[r.ref] { go(l) }
    }

    private func tour(_ l: MapList) {
        save.data.settings.visibleKinds.insert(l.id)
        if mode != .filters { mode = .filters }
        nav.focus = nil
        touring = l
        closePanel()
        if let s = pending(l.id, from: centerPanel, minus: underReticle?.list == l.id ? underReticle?.id : nil) { go(s) }
    }

    private func next(after l: Place) { if let s = pending(l.list, from: l.point, minus: l.id) { go(s) } }

    /// The nearest one on that list still missing. Those already seen on this tour do not come up again until it has gone all the way round.
    @State private var passed: [String] = []
    private func pending(_ list: String, from p: MapPoint, minus i: String?) -> Place? {
        let c = content.places.filter { $0.list == list && $0.id != i && !save.isDone("l/" + $0.id) && (save.data.settings.ultimateEdition || !$0.ultimateOnly) && hiddenSecret($0) == nil }
        if let i { passed.append(i) }
        let newTrophies = c.filter { !passed.contains($0.id) }
        if newTrophies.isEmpty { passed = [] }
        return (newTrophies.isEmpty ? c : newTrophies).min { $0.point.meters(to: p) < $1.point.meters(to: p) }
    }

    private func pin(_ p: MapPoint, _ n: String, _ place: String?) {
        if place != nil, save.data.destination?.place == place { removeDestination(); return }
        scene.stops = []
        save.data.destination = MapDestination(point: p, name: n, place: place)
    }

    private func removeDestination() { save.data.destination = nil }

    private func clearRoute() { route = nil; scene.route = []; scene.stops = [] }

    private func traceRoute() async {
        guard let d = save.data.destination?.point else { if scene.stops.isEmpty { route = nil; scene.route = [] }; return }
        route = nil
        scene.route = []
        guard let me = save.data.position else { return }
        let r = await Gps.shared.route(from: me, to: d)
        guard !Task.isCancelled else { return }
        route = r
        scene.route = r?.points ?? []
    }
}

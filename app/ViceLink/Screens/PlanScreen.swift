import SwiftUI

struct PlanScreen: View {
    @State var request: PlanRequest
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @Environment(PSNSync.self) private var psn
    @Environment(Navigator.self) private var nav
    @State private var plan: Plan?

    private static let regions = ["Vice City", "Vice Beach", "Port Gellhorn", "Key Lento", "Hamlet", "Ambrosia", "Capri", "Watson Bay", "Waning Sands", "Gloriana Key"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach([15, 30, 60, 120, 0], id: \.self) { m in let on = (request.minutes ?? 0) == m; Button(m == 0 ? loc("No rush") : Format.minutes(m)) { request.minutes = m == 0 ? nil : m }.font(.datum).buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 11).background(on ? AnyShapeStyle(Palette.coral) : AnyShapeStyle(.white.opacity(0.08)), in: .capsule).foregroundStyle(on ? Palette.backdrop : .white) } }
                    }
                    .scrollClipDisabled()
                    Picker(loc("What do you feel like doing"), selection: $request.focusKind) { ForEach(PlanFocus.allCases) { Text($0.name).tag($0) } }.pickerStyle(.menu).tint(.white)
                    if request.focusKind == .area { Picker(loc("Region"), selection: $request.region) { ForEach(Self.regions, id: \.self) { Text($0).tag(String?.some($0)) } }.pickerStyle(.menu).tint(.white) }
                    Toggle(loc("No story spoilers"), isOn: Bindable(save).data.settings.hideStory).font(.subheadline).tint(Palette.coral)
                }
                if let p = plan { result(p) } else { ProgressView(loc("Finding the best route…")).frame(maxWidth: .infinity).padding(.top, 60) }
            }
            .padding(20)
        }
        .backdrop()
        .navigationTitle(loc("Continue my platinum"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: RequestKey(p: request, s: save.data.settings.hideStory, m: save.data.marks, pos: save.data.position)) {
            if request.focusKind == .area, request.region == nil { request.region = Self.regions[0]; return }
            plan = nil
            plan = await Planner.suggest(request, Overview(c: content, p: save, psn: psn).situation)
        }
    }
    /// Collectibles of the same kind in a row read better as a single line.
    private struct RoadLeg: Identifiable {
        var first: Int
        var stops: [Stop]
        var id: Int { first }
        var minutes: Double { stops.reduce(0) { $0 + $1.minutes } + stops.dropFirst().reduce(0) { $0 + $1.travelMinutes } }
    }
    private static func legs(_ l: [Stop]) -> [RoadLeg] {
        var r: [RoadLeg] = []
        for (i, x) in l.enumerated() {
            if case .place = x.goal, let u = r.last?.stops.last, case .place = u.goal, u.reason == x.reason { r[r.count - 1].stops.append(x) } else { r.append(RoadLeg(first: i, stops: [x])) }
        }
        return r
    }

    private struct RequestKey: Equatable { var p: PlanRequest; var s: Bool; var m: [String: Mark]; var pos: MapPoint? }

    @ViewBuilder private func result(_ p: Plan) -> some View {
        if p.stops.isEmpty {
            ContentUnavailableView(loc("Nothing fits"), systemImage: "map", description: Text(p.skippedByChapter > 0 ? loc("There are \(p.skippedByChapter) goals that open up later in the story.") : loc("Try more time or another plan.")))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(loc("\(p.stops.count) stops, \(Format.minutes(p.minutes))")).font(.label(24))
                if let r = p.route { Text(loc("\(r.distanceText) by road. This is an estimate.")).foregroundStyle(Palette.muted) }
                if save.data.position == nil { Text(loc("Mark where you are on the map and the route will start there.")).font(.footnote).foregroundStyle(Palette.gold) }
            }
            HStack(spacing: 10) {
                Button { save.seguir(p.stops.map(\.goal)); save.openSession(); nav.companion = true } label: { Label(loc("Start"), systemImage: "gamecontroller.fill").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(Palette.coral)
                Button { nav.showOnMap(loc("Your plan"), p.stops.compactMap { q in q.point.map { Spot(name: q.title, point: $0) } }, route: true) } label: { Label(loc("View route"), systemImage: "map").frame(maxWidth: .infinity) }.buttonStyle(.glass)
            }
            .controlSize(.large)
            .font(.subheadline.weight(.semibold))
            let legs = Self.legs(p.stops)
            VStack(spacing: 0) {
                ForEach(legs) { t in
                    let i = t.first, x = t.stops[0], n = t.stops.count
                    Button { if n > 1 { nav.showOnMap(x.reason, t.stops.compactMap { q in q.point.map { Spot(name: q.title, point: $0) } }, route: true) } else { nav.open(x.goal) } } label: {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(spacing: 0) {
                                Text(n > 1 ? "\(i + 1)–\(i + n)" : "\(i + 1)").font(.label(n > 1 ? 11 : 16)).minimumScaleFactor(0.7).lineLimit(1).foregroundStyle(Palette.backdrop).frame(width: 36, height: 36).background(Palette.route, in: .circle)
                                if i + n < p.stops.count { Rectangle().fill(Palette.route.opacity(0.4)).frame(width: 2).frame(maxHeight: .infinity) }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                if x.travelMinutes >= 0.5 { Label(loc("\(Int(x.travelMinutes.rounded(.up))) min drive"), systemImage: "car").font(.caption).foregroundStyle(Palette.muted) }
                                Text(n > 1 ? loc("\(x.reason): \(n) in a row") : x.title).font(.headline).multilineTextAlignment(.leading)
                                Text(n > 1 ? loc("\(Format.minutes(Int(t.minutes.rounded(.up)))) including the drive between them") : "\(x.reason) · \(Format.minutes(Int(x.minutes.rounded(.up))))").font(.subheadline).foregroundStyle(Palette.muted).multilineTextAlignment(.leading)
                                let others = x.alsoCounts.compactMap { content.trophyById[$0]?.name }.prefix(2)
                                if !others.isEmpty { Text(loc("Also counts for \(others.formatted(.list(type: .and).locale(AppContext.locale)))")).font(.caption).foregroundStyle(Palette.gold).multilineTextAlignment(.leading) }
                            }
                            .padding(.bottom, 22)
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

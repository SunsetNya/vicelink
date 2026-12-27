import CoreLocation
import Foundation
import MapLibre
import SwiftUI
import Testing
@testable import ViceLink

@MainActor
struct ContentTests {
    static func load() async throws -> GameContent.Payload { try await GameContent.read() }

    @Test func wholePackLoads() async throws {
        let c = try await Self.load()
        #expect(c.pack.trophies.count == 55)
        #expect(c.pack.trophies.count { $0.kind == .platinum } == 1)
        #expect(c.pack.trophies.count { $0.kind == .gold } == 2)
        #expect(c.pack.trophies.count { $0.kind == .silver } == 6)
        #expect(c.pack.completion.count == 35)
        #expect(c.places.count > 11_000)
        #expect(c.pack.secrets.count > 100)
    }

    @Test func everyCitedPlaceExists() async throws {
        let c = try await Self.load(), ids = Set(c.places.map(\.id))
        let cited = c.pack.trophies.flatMap { $0.locations + $0.steps.compactMap(\.location) } + c.pack.secrets.flatMap(\.spots)
        for s in cited { if let l = s.loc { #expect(ids.contains(l), "missing \(l)") } }
    }

    @Test func hintsNeverRevealCodes() async throws {
        let c = try await Self.load()
        for s in c.pack.secrets {
            for k in s.stages.flatMap(\.codes) where k.value.count > 2 {
                #expect(!(s.safeName + s.summary + s.subtleHint + s.guidance).contains(k.value), "\(s.id) reveals \(k.value)")
            }
        }
    }

    @Test func coordinatesRoundTrip() {
        for p in [MapPoint(x: 160, y: 160), MapPoint(x: 573.4, y: 491.1), MapPoint(x: 832, y: 800)] {
            let q = MapPoint(p.coordinate)
            #expect(abs(q.x - p.x) < 0.001 && abs(q.y - p.y) < 0.001)
        }
    }
}

@MainActor
struct SearchTests {
    @Test(arguments: ["President Russo's bunker", "The mystery of the smashed clock", "Time travel", "The hotel safe", "The tree with the initials J and L", "The mystery of the three people", "The pizzeria easter egg", "Secrets that show up at 3 in the morning", "Trophies I can miss"])
    func expectedQueriesWork(_ q: String) async throws {
        let c = try await ContentTests.load(), b = SearchEngine()
        await b.prepare(c.pack, c.places, c.categories)
        let r = await b.search(q, limit: 8)
        print("QUERY \(q) -> " + r.map { "\($0.variant.rawValue):\($0.title) [\(String(format: "%.1f", $0.points))]" }.joined(separator: " | "))
        #expect(!r.isEmpty)
    }

    @Test func forgivesTypos() async throws {
        let c = try await ContentTests.load(), b = SearchEngine()
        await b.prepare(c.pack, c.places, c.categories)
        #expect(await b.search("sneaktief", limit: 3).contains { $0.ref == "sneakthief" })
    }

    @Test(arguments: [("secrets at 3 in the morning", 180), ("at 11 pm", 1380), ("3 am", 180), ("at 22:30", 1350), ("midnight", 0), ("secretos a las 3 de la manana", 180), ("a las 11 de la noche", 1380), ("medianoche", 0)])
    func understandsTheTime(_ t: String, _ minute: Int) { #expect(SearchLanguage.english.clockTime(t) == minute) }

    @Test func noTimeWhereThereIsNone() {
        for t in ["the lighthouse", "el faro", "3 people", "level 5"] { #expect(SearchLanguage.spanish.clockTime(t) == nil, "\(t)") }
    }

    @Test func pluralsMatchTheirSingular() {
        for (a, b) in [("houses", "house"), ("boxes", "box"), ("stories", "story"), ("clocks", "clock"), ("glass", "glass")] { #expect(SearchLanguage.english.root(a) == SearchLanguage.english.root(b), "\(a)") }
        for (a, b) in [("camiones", "camion"), ("faros", "faro")] { #expect(SearchLanguage.spanish.root(a) == SearchLanguage.spanish.root(b), "\(a)") }
    }
}

struct LanguageTests {
    @Test func bothLanguagesHaveEveryText() throws {
        func table(_ l: String) -> [String: String] { Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: l).flatMap { NSDictionary(contentsOf: $0) as? [String: String] } ?? [:] }
        let a = table("en"), b = table("es")
        #expect(a.count > 500 && Set(a.keys) == Set(b.keys))
        #expect(b["Set destination"] == "Fijar destino" && a["Set destination"] == "Set destination")
    }

    @Test func patternsAreFilledInAnyOrder() {
        let t: LocalizedText = "\(3) of \("ten") is 50%"
        #expect(t.key == "%@ of %@ is 50%%" && t.filled(t.key) == "3 of ten is 50%")
        #expect(t.filled("50%% : %2$@ / %1$@") == "50% : ten / 3")
    }

    @Test func bothGuidesSayTheSame() async throws {
        let en = try await GameContent.decodeFile(ContentPack.self, "guides.en"), es = try await GameContent.decodeFile(ContentPack.self, "guides.es")
        #expect(en.trophies.map(\.id) == es.trophies.map(\.id) && en.secrets.map(\.id) == es.secrets.map(\.id))
        #expect(zip(en.trophies, es.trophies).allSatisfy { $0.steps.count == $1.steps.count && $0.prerequisites.count == $1.prerequisites.count })
        #expect(en.trophies.first?.whatToDo != es.trophies.first?.whatToDo)
        let a = try await GameContent.decodeFile([Place].self, "places.en"), b = try await GameContent.decodeFile([Place].self, "places.es")
        #expect(a.map(\.id) == b.map(\.id) && zip(a, b).allSatisfy { $0.list == $1.list })
    }

    @Test func everyButtonHasItsDrawing() {
        for c in Console.allCases { for b in ControllerButton.allCases { if let s = b.symbol(c) { #expect(UIImage(systemName: s) != nil, "\(s)") }; #expect(!b.name(c).isEmpty) } }
        #expect(UIImage(systemName: Console.playstation.symbol) != nil && UIImage(systemName: Console.xbox.symbol) != nil)
        #expect(GuideText.parts("Press {square} or {L2} now") == [.text("Press "), .button(.square), .text(" or "), .button(.l2), .text(" now")])
        #expect(GuideText.parts("{triangle}") == [.button(.triangle)] && GuideText.parts("a {nothing} b").count == 2)
    }

    @Test func theFirstSavesAreConverted() throws {
        let v = Data(#"{"version":1,"marcas":{"t/ten-pin":{"origen":"psn","fecha":0},"l/safe-001":{"origen":"captura","fecha":1}},"conteos":{"c/vaults":{"valor":4,"total":8,"origen":"captura","fecha":2}},"notas":{"nota":"nota"},"pistas":{"s/x":2},"activos":[{"objetivo":{"trofeo":{"_0":"ten-pin"}},"paso":2,"fecha":3}],"capitulo":4,"origenCapitulo":"psn","historiaTerminada":true,"ajustes":{"tiposVisibles":["waink","shop:Cajero automático"],"textoGrande":true},"bienvenidaVista":true}"#.utf8)
        let d = try #require(SaveGame.decodeSave(v))
        #expect(d.marks["t/ten-pin"]?.origin == .psn && d.marks["l/safe-001"]?.origin == .capture && d.tallies["c/vaults"]?.value == 4)
        #expect(d.notes["nota"] == "nota" && d.hints["s/x"] == 2 && d.activeGoals.first?.goal == .trophy("ten-pin") && d.activeGoals.first?.step == 2)
        #expect(d.chapter == 4 && d.chapterOrigin == .psn && d.storyFinished && d.settings.largeText && d.welcomeSeen)
        #expect(d.settings.visibleKinds == ["waink", "shop:ATM"] && d.settings.console == .playstation)
    }

    /// Every field of the first builds, with ids that used to be in Spanish.
    @Test func aWholeOldSaveIsConverted() async throws {
        let v = Data(#"{"version":1,"marcas":{"s/isla-sos":{"origen":"manual","fecha":10},"e/project-rumba/reloj":{"origen":"manual","fecha":11},"e/ref-casa-san-andreas/unica":{"origen":"estimado","fecha":12},"p/dinero-capitulo-1":{"origen":"manual","fecha":13}},"conteos":{},"favoritos":["t/ten-pin","s/isla-sos"],"notas":{"s/isla-sos":"titulo"},"pistas":{"s/isla-sos":3},"marcadores":[{"id":"6F9619FF-8B86-D011-B42D-00CF4FC964FF","nombre":"Casa","nota":"valor","color":"coral","punto":{"x":500.5,"y":400},"fecha":14}],"capitulo":2,"origenCapitulo":"captura","historiaTerminada":false,"porcentajeJuego":{"valor":41.2,"origen":"captura","fecha":15},"segundosJuego":{"valor":3600,"origen":"psn","fecha":16},"reloj":{"minutoBase":600,"instante":17,"enPausa":false},"posicion":{"x":1,"y":2},"destino":{"punto":{"x":3,"y":4},"nombre":"Muelle","lugar":"safe-001"},"activos":[{"objetivo":{"secreto":{"_0":"isla-sos"}},"paso":1,"fecha":18}],"sesiones":[{"id":"6F9619FF-8B86-D011-B42D-00CF4FC964FE","inicio":19,"fin":20,"hechos":["s/isla-sos","t/ten-pin"]}],"avisos":[{"id":"6F9619FF-8B86-D011-B42D-00CF4FC964FD","titulo":"El tren","vence":21}],"ajustes":{"nivelAyuda":3,"ocultarHistoria":false,"edicionUltimate":true,"pantallaEncendida":false,"mapaDeDia":true,"mapaSigueReloj":false,"textoGrande":true,"ocultarHechos":true,"tiposVisibles":["card"],"leerCapturas":true,"minutosPorDia":120},"bienvenidaVista":true,"capturasLeidas":["a.jpg"],"novedadesVistas":22}"#.utf8)
        let d = try #require(SaveGame.decodeSave(v)), secrets = try await ContentTests.load().pack.secrets
        #expect(d.marks.keys.sorted() == ["e/project-rumba/reception-clock", "e/ref-san-andreas-house/only", "p/money-outside-family-savings", "s/sos-island"])
        #expect(secrets.contains { $0.id == "sos-island" })
        #expect(d.favorites == ["t/ten-pin", "s/sos-island"] && d.notes == ["s/sos-island": "titulo"] && d.hints == ["s/sos-island": 3])
        #expect(d.markers.first?.name == "Casa" && d.markers.first?.note == "valor" && d.markers.first?.point.x == 500.5)
        #expect(d.chapter == 2 && d.chapterOrigin == .capture && d.gamePercent?.value == 41.2 && d.gameSeconds?.value == 3600)
        #expect(d.clock.baseMinute == 600 && !d.clock.paused && d.position?.y == 2 && d.destination?.name == "Muelle" && d.destination?.place == "safe-001")
        #expect(d.activeGoals.first?.goal == .secret("sos-island") && d.sessions.first?.doneKeys == ["s/sos-island", "t/ten-pin"] && d.sessions.first?.end != nil)
        #expect(d.reminders.first?.title == "El tren" && d.readCaptures == ["a.jpg"] && d.welcomeSeen)
        let s = d.settings
        #expect(s.hintLevel == 3 && !s.hideStory && s.ultimateEdition && !s.keepScreenOn && s.dayMap && !s.mapFollowsClock && s.largeText && s.hideDone && s.visibleKinds == ["card"] && s.readCapturesEnabled && s.minutesPerDay == 120)
    }
}

struct RoutingTests {
    @Test func goesByRoad() async throws {
        let r = try #require(await Gps().route(from: MapPoint(x: 573.3, y: 492), to: MapPoint(x: 503.9, y: 489.7)))
        #expect(r.points.count > 20)
        #expect(r.meters > 2300 && r.meters < 9000)
        #expect(r.seconds > 60)
    }
}

@MainActor
struct ProgressTests {
    private var lines: [CompletionLine] { get async throws { try await ContentTests.load().pack.completion } }

    @Test func readsTheGameScreen() async throws {
        let l = try await lines
        func v(_ r: Reading, _ i: String) -> Double? { r.data.first { $0.line == i }?.value }
        let en = ProgressReader.interpret(["TOTAL PROGRESS", "100% COMPLETION  76.5 %", "STORY & TASKS", "STORY COMPLETION  100.0 %", "GANG OPERATIONS CLEARED  27 / 39", "STICK UPS FULLY COMPLETED  11 / 50", "NARCOTICS FENCED  $12,680 / $100,000", "VAULTS HIT  4 / 8", "BASKETBALL HOOPS  6 / 90", "7 / 10"], l)
        #expect(en.percent == 76.5)
        #expect(v(en, "story") == 100 && v(en, "gang-operations") == 27 && v(en, "stick-ups") == 11 && v(en, "narcotics-fenced") == 12_680 && v(en, "vaults") == 4 && v(en, "basketball-hoops") == 6)
        #expect(en.data.count == 6, "the cursor position is not progress")
        let es = ProgressReader.interpret(["PROGRESO TOTAL", "PROGRESO AL 100 %  78.7 %", "HISTORIA Y TAREAS", "NARCÓTICOS VENDIDOS A PERISTAS  29 070 $ / 100 000 $"], l)
        #expect(es.percent == 78.7 && v(es, "narcotics-fenced") == 29_070)
        let spainSpanish = ProgressReader.interpret(["PROGRESO AL 100 %  41.2 %", "ATRACOS COMPLETADOS AL 100 %  11 / 50", "CÁMARAS ACORAZADAS  4 / 8"], l)
        #expect(spainSpanish.percent == 41.2 && v(spainSpanish, "stick-ups") == 11, "the row has \"100%\" in its name and its count next to it")
        let before = ProgressReader.interpret(["PARTNER PROGRESS", "STORY COMPLETION  30.8 %", "TIME PLAYED  39:27:22", "TIME PLAYED AS JASON  20:11:02"], l)
        #expect(before.percent == nil && v(before, "story") == 30.8 && before.seconds == 142_042)
    }

    @Test func completionMatchesARealScreen() async throws {
        // A published screenshot with all 35 rows readable and a total of 76.5%.
        let v: [Double] = [100, 100, 27, 7, 2, 5, 11, 100_000, 100_000, 250_000, 4, 200_000, 2, 0, 13, 3, 12, 3, 6, 2, 54, 9, 0, 5, 2, 0, 1, 6, 1, 6, 20, 0, 200, 50, 60]
        let l = try await lines, p = l.reduce(0) { $0 + ($1.weight ?? 0) }
        #expect(p == 100)
        let t = zip(l, v).reduce(0) { $0 + ($1.0.weight ?? 0) * min(1, $1.1 / $1.0.goal) }
        #expect(abs(t - 76.5) < 0.06, "got \(t)")
    }

    @Test func inventsNothingFromAnotherScreen() async throws {
        #expect(ProgressReader.interpret(["Vice City", "Radio: Flash FM", "Jason"], try await lines).isEmptyReading)
    }

    @Test func reliableDataIsNotOverwritten() {
        let p = SaveGame(file: .temporaryDirectory.appending(path: UUID().uuidString))
        p.tally("c/x", 10, origin: .psn)
        p.tally("c/x", 4, origin: .manual)
        #expect(p.tallyFor("c/x")?.value == 10)
        p.setMark("t/x", true, origin: .manual)
        p.setMark("t/x", true, origin: .psn)
        #expect(p.mark("t/x")?.origin == .psn)
    }

    @Test func saveGameRoundTrips() async {
        let u = URL.temporaryDirectory.appending(path: UUID().uuidString), p = SaveGame(file: u)
        p.setMark("s/faro", true)
        p.data.notes["s/faro"] = "climb it at night"
        await p.saveNow()
        let q = SaveGame(file: u)
        #expect(q.isDone("s/faro") && q.data.notes["s/faro"] == "climb it at night")
        // With the file damaged, the previous copy is used.
        await q.saveNow()
        try? Data("broken".utf8).write(to: u)
        #expect(SaveGame(file: u).isDone("s/faro"))
    }

    @Test func spoilersAreHiddenByChapter() {
        let p = SaveGame(file: .temporaryDirectory.appending(path: UUID().uuidString))
        p.data.chapter = 3
        #expect(p.isSafe(chapter: 2, spoils: true))
        #expect(!p.isSafe(chapter: 3, spoils: true))
        #expect(p.isSafe(chapter: 5, spoils: false))
        p.data.storyFinished = true
        #expect(p.isSafe(chapter: 5, spoils: true))
    }
}

struct ClockTests {
    @Test func tracksGameTime() {
        var r = LeonidaClock.initial
        let t = Date(timeIntervalSince1970: 1_800_000_000), d = LeonidaClock.standardDay
        // By day, six seconds per minute.
        r.put(720, now: t)
        #expect(abs(r.minute(at: t.addingTimeInterval(360), day: d) - 780) < 0.01)
        #expect(abs(r.wait(until: 780, at: t, day: d) - 360) < 0.01)
        // The one full-day measurement: 56 real minutes went by from 20:31 to 9:38.
        r.put(1231, now: t)
        #expect(abs(r.wait(until: 578, at: t, day: d) / 60 - 56) < 1.5)
        #expect(abs(r.minute(at: t.addingTimeInterval(d * 60), day: d) - 1231) < 0.01)
        let m = r.margin(until: 120, at: t, day: d), e = r.wait(until: 120, at: t, day: d)
        #expect(m.short < e && e < m.long)
        // There are 21 in-game hours until 20:00: sleeping until 18:00 leaves two.
        r.put(1380, now: t)
        #expect(r.nap(until: 1200, at: t, day: d)?.bed == 1080)
        #expect(r.nap(until: 1390, at: t, day: d) == nil)
        #expect(TimeWindow(from: "22:00", until: "04:00").includes(120))
        #expect(!TimeWindow(from: "22:00", until: "04:00").includes(720))
    }

    @Test func readsPlayStationData() {
        #expect(PSNSync.duration("PT243H18M48S") == 875_928)
        #expect(PSNSync.date("2026-11-20T03:14:07Z") != nil)
        #expect(PSNSync.date("2026-11-20T03:14:07.120Z") != nil)
        #expect(PSNSync.key("T**s Ass Drug Money") == PSNSync.key("T**s Ass Drug Money"))
        #expect(PSNSync.key("Vice City, Baby!") == "vicecitybaby")
    }

    @Test func readsTheMysteryNotebook() {
        let n = NewsFeed.parseNotebook("# D\n\n## 2026-12-24: CONSUME, a hidden dwelling ([file](claims/other.md))\n\nSeven sculptures ([The Four](m.md)).\n")
        #expect(n.count == 1 && n[0].date == "2026-12-24" && n[0].title == "CONSUME, a hidden dwelling" && n[0].text == "Seven sculptures (The Four).")
    }
}

@MainActor
struct PlanTests {
    private func situation(_ c: GameContent.Payload, chapter: Int) -> PlayerSituation {
        PlayerSituation(trophies: c.pack.trophies, completion: c.pack.completion, secrets: c.pack.secrets, places: c.places, pointFor: Dictionary(c.places.map { ($0.id, $0.point) }, uniquingKeysWith: { a, _ in a }), doneKeys: [], earnedTrophies: [], tallies: [:], psnProgress: [:], chapter: chapter, storyFinished: false, spoilerFree: true, ultimate: false, position: MapPoint(x: 503.9, y: 489.7), gameMinute: 720)
    }

    @Test(arguments: [15, 30, 60]) func fitsInTime(_ m: Int) async throws {
        let c = try await ContentTests.load()
        let p = await Planner.suggest(PlanRequest(minutes: m, focusKind: .platinum), situation(c, chapter: 3))
        print("PLAN \(m) min: \(p.minutes) min, " + p.stops.map { "\($0.title) (\(Int($0.minutes))+\(Int($0.travelMinutes)))" }.joined(separator: " > "))
        #expect(!p.stops.isEmpty)
        #expect(p.minutes <= m * 11 / 10 + 1, "asked for \(m), suggests \(p.minutes)")
    }

    @Test func respectsTheChapter() async throws {
        let c = try await ContentTests.load()
        let p = await Planner.suggest(PlanRequest(minutes: 120, focusKind: .platinum), situation(c, chapter: 1))
        for x in p.stops { if case .trophy(let i) = x.goal { #expect((c.pack.trophies.first { $0.id == i }?.minChapter ?? 1) <= 1) } }
    }
}

@MainActor
struct MapTests {
    @Test func everyPlaceHasItsList() async throws {
        let c = try await ContentTests.load(), i = PlaceIndex.build(c.places, c.categories), lists = i.flatMap(\.lists)
        #expect(i.count == 10)
        #expect(Set(lists.map(\.id)).count == lists.count)
        #expect(lists.reduce(0) { $0 + $1.total } == c.places.count)
        #expect(i.first { $0.id == "vehicles" }?.lists.contains { $0.name == "Gas stations" } == true)
        for l in lists { #expect(!l.name.isEmpty, "\(l.id) has no name") }
    }

    @Test func countedPlacesMatchTheGame() async throws {
        let c = try await ContentTests.load(), no = Set(c.pack.notCounted)
        func n(_ k: String) -> Int { c.places.count { $0.k == k && !no.contains($0.id) } }
        #expect(n("race") == 40 && n("flamingo") == 125 && n("gang") == 39 && n("basejump") == 25)
        #expect(n("stunt") + n("bridge") + n("knife") + n("basejump") == 397)
    }

    @Test func hiddenTrophiesUnlockByLevel() async throws {
        let t = try await ContentTests.load().pack.trophies
        for i in ["challenging-tank", "lets-go-bowling", "catch-me-if-you-can"] { #expect(t.first { $0.id == i }?.hasHints == true, "\(i) gives the solution away") }
    }

    @Test func gridFindsTheNearest() async throws {
        let l = try await ContentTests.load().places, r = PointGrid(l.map(\.point))
        for p in [MapPoint(x: 503.9, y: 489.7), MapPoint(x: 300.2, y: 700.4), MapPoint(x: 640, y: 512)] {
            let a = r.nearest(to: p, radius: 40), b = l.map { hypot($0.x - p.x, $0.y - p.y) }.min()
            #expect(a != nil && abs(a!.distance - b!) < 1e-9)
        }
        #expect(r.nearest(to: MapPoint(x: -500, y: -500), radius: 14) == nil)
    }

    @Test func styleURLsPointToExistingFiles() throws {
        for d in [true, false] {
            let u = try #require(MapStyleFile.url(day: d)), t = try String(contentsOf: u, encoding: .utf8)
            #expect(!t.contains("MAP/") && !t.contains("TILES/"))
            for m in t.matches(of: /"(?:pmtiles:\/\/)?(file:\/\/[^"]+)"/) { #expect(FileManager.default.fileExists(atPath: URL(string: String(m.1))!.path), "missing \(m.1)") }
        }
    }

    @Test func olderSavesAreNotLost() throws {
        // It lacks almost every field, as if an earlier version had saved it.
        let v = Data(#"{"marcas":{"s/faro":{"origen":"manual","fecha":0}},"capitulo":3,"ajustes":{"nivelAyuda":4}}"#.utf8)
        let d = try #require(SaveGame.decodeSave(v))
        #expect(d.marks["s/faro"] != nil && d.chapter == 3 && d.settings.hintLevel == 4 && d.settings.keepScreenOn && d.sessions.isEmpty)
        #expect(SaveGame.decodeSave(Data("{}".utf8)) == nil)
    }
}

@MainActor
struct CelebrationTests {
    /// The rays used to stretch the whole screen and the trophy's name was cut off at the sides.
    @Test func celebrationFitsTheScreen() {
        let t = PSNTrophy(id: 0, spanishName: "Colección a resguardo", englishName: "Little Boxes", spanishDetail: "Compra todos los garajes.", englishDetail: "Buy every garage.", kind: .bronze, hidden: false, earned: true, rarity: 13.3)
        for screen in [CGSize(width: 375, height: 667), CGSize(width: 402, height: 874), CGSize(width: 874, height: 402)] {
            let m = UIHostingController(rootView: TrophyCelebration(trophy: t) {}).sizeThatFits(in: screen)
            #expect(m.width <= screen.width && m.height <= screen.height, "takes \(m) in \(screen)")
        }
    }
}

/// A fake finger: it hands the map the same steps a real one would.
private final class FakeFinger: UIPanGestureRecognizer {
    var phase = UIGestureRecognizer.State.possible, step = CGPoint.zero, fling = CGPoint.zero
    override var state: UIGestureRecognizer.State { get { phase } set { phase = newValue } }
    override func translation(in v: UIView?) -> CGPoint { step }
    override func setTranslation(_ t: CGPoint, in v: UIView?) { step = t }
    override func velocity(in v: UIView?) -> CGPoint { fling }

    func drag(_ m: MapCanvas, _ d: CGPoint, fling v: CGPoint) {
        for (f, p) in [(.began, .zero), (.changed, d), (.ended, .zero)] as [(UIGestureRecognizer.State, CGPoint)] {
            phase = f
            step = p
            fling = f == .ended ? v : .zero
            m.perform(Selector(("handlePanGesture:")), with: self)
        }
    }
}

@MainActor
struct CameraTests {
    /// What used to close the app on the iPhone: a fling, then the finger down again while the map glides next to an icon.
    @Test func touchingAGlidingMapDoesNotCrash() async throws {
        let places = try await ContentTests.load().places, flamingo = places.first { $0.k == "flamingo" }
        let l = try #require(flamingo)
        var e = MapScene(), snaps = 0
        e.stamp = 1
        e.marks = [.init(place: l, isDone: false, color: "#F3BE62")]
        let view = LeonidaMap(day: false, is3D: false, scene: e, order: nil, commandStamp: 0, margin: UIEdgeInsets(top: 60, left: 0, bottom: 150, right: 0), onMapTap: { _ in }, onSnap: { if $0 != nil { snaps += 1 } }, onCameraMove: { _, _ in })
        var room: UIWindowScene?
        for _ in 0..<300 {
            room = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            if room != nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let windowScene = try #require(room), w = UIWindow(windowScene: windowScene)
        w.rootViewController = UIHostingController(rootView: view)
        w.makeKeyAndVisible()
        defer { w.isHidden = true }
        func search(_ v: UIView) -> MapCanvas? {
            if let m = v as? MapCanvas { return m }
            for s in v.subviews { if let m = search(s) { return m } }
            return nil
        }
        var m: MapCanvas?
        for _ in 0..<600 {
            m = search(w)
            if (m?.delegate as? LeonidaMap.Coordinator)?.painted == true { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let map = try #require(m), finger = FakeFinger(target: nil, action: nil)
        try #require((map.delegate as? LeonidaMap.Coordinator)?.painted == true, "the map never finished loading")
        func farAway() -> Double { let p = map.convert(l.coordinate, toPointTo: map), c = map.visibleCenter; return hypot(p.x - c.x, p.y - c.y) }

        for i in 0..<40 {
            map.setCenter(l.coordinate, zoomLevel: 9, animated: false)
            finger.drag(map, CGPoint(x: i % 2 == 0 ? 9 : -9, y: 4), fling: CGPoint(x: 500, y: -300))
            if i % 4 == 3 { try await Task.sleep(for: .milliseconds(30)) }
            map.touchesBegan([], with: nil)
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(snaps > 0, "the reticle never snapped: the test proves nothing")

        // And when released slowly, the icon still ends up in the centre.
        map.setCenter(l.coordinate, zoomLevel: 9, animated: false)
        finger.drag(map, CGPoint(x: 11, y: 5), fling: .zero)
        #expect(farAway() > 5)
        for _ in 0..<80 where farAway() > 1.5 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(farAway() <= 1.5, "the magnet did not centre it")
    }
}

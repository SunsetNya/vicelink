import Foundation
setbuf(stdout, nil)
let root = URL(fileURLWithPath: CommandLine.arguments[1]), language = AppLanguage(rawValue: CommandLine.arguments[2]) ?? .english
AppContext.use(language, .playstation)
print("== \(language.name)")
func reads<T: Decodable>(_ t: T.Type, _ n: String) -> T { try! JSONDecoder().decode(t, from: Data(contentsOf: root.appendingPathComponent("data/\(n).json"))) }
let pack = reads(ContentPack.self, "guides.\(language.rawValue)"), places = reads([Place].self, "places.\(language.rawValue)"), categories = reads([PlaceCategory].self, "categories.\(language.rawValue)")
var failed = 0
func verify(_ ok: Bool, _ t: String) { if !ok { failed += 1 }; print(ok ? "OK   " : "FAIL ", t) }
verify(pack.trophies.count == 55 && pack.completion.count == 35 && places.count > 11_000, "data: \(pack.trophies.count) trophies, \(pack.completion.count) lines, \(pack.secrets.count) secrets, \(places.count) places")

let b = SearchEngine()
await b.prepare(pack, places, categories)
let english = [("President Russo's bunker", "project-rumba"), ("The mystery of the smashed clock", "project-rumba"), ("Time travel", "vice-city-portal"), ("The hotel safe", "marbelle-hotel"), ("The tree with the initials J and L", "j-l-couples-initials"), ("The mystery of the three people", "port-gellhorn-killings"), ("The pizzeria easter egg", "ref-breaking-bad-pizza"), ("Secrets that show up at 3 in the morning", ""), ("Trophies I can miss", ""), ("ghost ship", "ghost-ship"), ("sneaktief", "sneakthief"), ("malibu portal", "vice-city-portal"), ("port gellhorn killer", "port-gellhorn-killings"), ("swamp ape man", "skunk-ape"), ("flamingos with drugs", "flamingo-spill"), ("ufo abduction", "south-point-bunker")]
let spanishQueries = [("El búnker del presidente Russo", "project-rumba"), ("El misterio del reloj destrozado", "project-rumba"), ("El viaje en el tiempo", "vice-city-portal"), ("La caja fuerte del hotel", "marbelle-hotel"), ("El árbol con las iniciales J y L", "j-l-couples-initials"), ("El misterio de las tres personas", "port-gellhorn-killings"), ("El Easter egg de la pizzería", "ref-breaking-bad-pizza"), ("Secretos que aparecen a las 3 de la mañana", ""), ("Trofeos que puedo perder", ""), ("barco fantasma", "ghost-ship"), ("sneaktief", "sneakthief"), ("portal del malibu", "vice-city-portal"), ("asesino de port gellhorn", "port-gellhorn-killings"), ("hombre mono del pantano", "skunk-ape"), ("flamencos con droga", "flamingo-spill"), ("abducción ovni", "south-point-bunker")]
for (q, wait) in language == .english ? english : spanishQueries {
    let t = Date(), r = await b.search(q, limit: 8), ms = Int(Date().timeIntervalSince(t) * 1000), a = await b.answer(q)
    let ok = wait.isEmpty ? !r.isEmpty : r.prefix(4).contains { $0.ref == wait } || a?.secrets.contains(wait) == true
    verify(ok, "\"\(q)\" \(ms) ms" + (a == nil ? "" : " [answer]") + " -> " + r.prefix(5).map { "\($0.ref) \(Int($0.points))" }.joined(separator: ", "))
}
let ids = Dictionary(places.map { ($0.id, $0.point) }, uniquingKeysWith: { a, _ in a })
func situation(_ cap: Int, end: Bool = false) -> PlayerSituation { PlayerSituation(trophies: pack.trophies, completion: pack.completion, secrets: pack.secrets, places: places, pointFor: ids, doneKeys: [], earnedTrophies: [], tallies: [:], psnProgress: [:], chapter: cap, storyFinished: end, spoilerFree: true, ultimate: false, position: MapPoint(x: 503.9, y: 489.7), gameMinute: 1320) }
for (m, i, cap) in [(15, PlanFocus.platinum, 1), (30, .platinum, 3), (60, .platinum, 4), (60, .easyOnes, 4), (60, .secrets, 3), (30, .explore, 2), (60, .completion, 5), (60, .area, 5)] {
    let t = Date(), p = await Planner.suggest(PlanRequest(minutes: m, focusKind: i, region: i == .area ? "Vice Beach" : nil), situation(cap, end: cap == 5))
    // With plenty of collectibles nearby, a plan that leaves a third of the time empty is wrong.
    let full = ![.completion, .area].contains(i) || p.minutes >= m * 2 / 3
    verify(!p.stops.isEmpty && full && p.minutes <= Int(Double(m) * 1.1) + 1, "plan \(m) min \(i.rawValue) ch \(cap): \(p.minutes) min, \(p.route?.distanceText ?? "no route"), \(Int(Date().timeIntervalSince(t) * 1000)) ms -> " + p.stops.map { "\($0.title) (\(Int($0.minutes))+\(Int($0.travelMinutes)))" }.joined(separator: " > "))
}
let g = await Gps().route(from: MapPoint(x: 573.3, y: 492), to: MapPoint(x: 503.9, y: 489.7))
verify((g?.meters ?? 0) > 2300 && (g?.meters ?? 0) < 9000, "GPS Vice Beach to Vice City: \(g?.distanceText ?? "nothing"), \(Int((g?.seconds ?? 0) / 60)) min")
let l = ProgressReader.interpret(["TOTAL PROGRESS", "100% COMPLETION  76.5 %", "STORY & TASKS", "STORY COMPLETION  100.0 %", "GANG OPERATIONS CLEARED  27 / 39", "STICK UPS FULLY COMPLETED  11 / 50", "NARCOTICS FENCED  $12,680 / $100,000", "VAULTS HIT  4 / 8", "BASKETBALL HOOPS  6 / 90", "7 / 10"], pack.completion)
verify(l.percent == 76.5 && l.data.count == 6, "reader in English: \(l.percent ?? -1)%, " + l.data.map { "\($0.line)=\($0.value)" }.joined(separator: " "))
let e = ProgressReader.interpret(["PROGRESO TOTAL", "COMPLETADO AL 100%  62.1 %", "HISTORIA Y TAREAS", "PROGRESO DE LA HISTORIA  100.0 %", "NARCÓTICOS VENDIDOS A PERISTAS  29 070 $ / 100 000 $", "BÓVEDAS ASALTADAS  2 / 8", "CANASTAS DE BÁSQUETBOL  14 / 90", "ANIMALES  31 / 100"], pack.completion)
verify(e.percent == 62.1 && e.data.count == 5, "reader in Spanish: \(e.percent ?? -1)%, " + e.data.map { "\($0.line)=\($0.value)" }.joined(separator: " "))
let spanish = ProgressReader.interpret(["PROGRESO AL 100 %  41.2 %", "ATRACOS COMPLETADOS AL 100 %  11 / 50"], pack.completion)
verify(spanish.percent == 41.2 && spanish.data.first?.line == "stick-ups" && spanish.data.first?.value == 11, "reader in Spain's Spanish: \(spanish.percent ?? -1)%, " + spanish.data.map { "\($0.line)=\($0.value)" }.joined(separator: " "))
var rel = LeonidaClock.initial; let t0 = Date(timeIntervalSince1970: 1_800_000_000), dn = LeonidaClock.standardDay
rel.put(1231, now: t0)
verify(abs(rel.wait(until: 578, at: t0, day: dn) / 60 - 56) < 1.5 && abs(rel.minute(at: t0.addingTimeInterval(dn * 60), day: dn) - 1231) < 0.01, "clock: from 20:31 to 9:38, \(Int(rel.wait(until: 578, at: t0, day: dn) / 60)) min (measured: 56); one day, \(Int(dn)) min")
let f = ProgressReader.interpret(["PARTNER PROGRESS", "STORY COMPLETION  30.8 %", "TIME PLAYED  39:27:22", "TIME PLAYED AS JASON  20:11:02"], pack.completion)
verify(f.percent == nil && f.seconds == 142_042 && f.data.first?.value == 30.8, "reader before the credits: \(f.seconds ?? 0) s")
print(failed == 0 ? "ALL GOOD" : "\(failed) FAILURES")

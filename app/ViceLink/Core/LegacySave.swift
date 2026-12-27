import Foundation

/// The first builds stored everything with Spanish field names. This turns those files into the current format, so nobody loses their progress.
nonisolated enum LegacySave {
    private static let keys: [String: String] = [
        "acceso": "access", "activos": "activeGoals", "ajustes": "settings", "avisos": "reminders", "bienvenidaVista": "welcomeSeen", "caducaAcceso": "accessExpires",
        "caducaPase": "passExpires", "caducaRenovacion": "refreshExpires", "capitulo": "chapter", "capturasLeidas": "readCaptures", "cien": "completion", "conteos": "tallies",
        "destino": "destination", "edicionUltimate": "ultimateEdition", "enPausa": "paused", "favoritos": "favorites", "fecha": "date", "fin": "end",
        "hechos": "doneKeys", "historiaTerminada": "storyFinished", "inicio": "start", "instante": "instant", "leerCapturas": "readCapturesEnabled", "lugar": "place",
        "mapaDeDia": "dayMap", "mapaSigueReloj": "mapFollowsClock", "marcadores": "markers", "marcas": "marks", "minutoBase": "baseMinute", "minutosPorDia": "minutesPerDay",
        "nivelAyuda": "hintLevel", "nombre": "name", "nota": "note", "notas": "notes", "novedadesVistas": "newsSeen", "objetivo": "goal",
        "ocultarHechos": "hideDone", "ocultarHistoria": "hideStory", "origen": "origin", "origenCapitulo": "chapterOrigin", "pantallaEncendida": "keepScreenOn", "pase": "pass",
        "paso": "step", "pistas": "hints", "porcentajeJuego": "gamePercent", "posicion": "position", "punto": "point", "reloj": "clock",
        "renovacion": "refresh", "secreto": "secret", "segundosJuego": "gameSeconds", "sesiones": "sessions", "textoGrande": "largeText", "tiposVisibles": "visibleKinds",
        "titulo": "title", "trofeo": "trophy", "valor": "value", "vence": "dueDate",
    ]
    private static let origins = ["captura": "capture", "estimado": "estimated"]
    /// Map lists that split a kind by type used the type's Spanish name.
    private static let types: [String: String] = [
        "Aeropuerto": "Airport", "Alquiler de vehículos": "Vehicle rental", "Aparcamiento": "Parking Garage", "Cafetería con comida para llevar": "Cafe Takeout", "Cafetería y comida para llevar": "Café and takeout", "Cajero automático": "ATM",
        "Cargador de vehículos eléctricos": "EV charger", "Cine": "Cinema", "Coche Wyman": "Wyman Car", "Comida callejera": "Street food", "Comida y bebida": "Food and drink", "Concesionario de coches": "Car Dealership",
        "Discoteca": "Nightclub", "Electrónica": "Electronics", "Estación": "Station", "Estudio de tatuajes": "Tattoo parlour", "Ferri": "Ferry", "Gasolinera": "Gas station",
        "Gimnasio": "Gym", "Helipuerto": "Helipad", "Lavadero de coches": "Car wash", "Misión secundaria": "Side Mission", "Naufragio": "Shipwreck", "Parada de autobús": "Bus stop",
        "Peluquería": "Hair salon", "Perista": "Fence", "Puerto deportivo": "Marina", "Punto de aparición de animales": "Animal Spawn", "Punto de armadura": "Armor Spawn", "Quedada de coches": "Car Meet",
        "Ropa de recuerdo": "Clothing Souvenir", "Ropa deportiva": "Clothing Sportswear", "Taller de personalización": "Mod shop", "Tienda de móviles": "Phone Store", "Tienda de ropa": "Clothes shop", "Zapatería": "Shoe shop",
    ]

    /// Returns nil when the file is not in the old format.
    static func modernised(_ d: Data) -> Data? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], j.keys.contains(where: { keys[$0] != nil }) else { return nil }
        return try? JSONSerialization.data(withJSONObject: convert(j, free: false))
    }

    /// Some guides had Spanish ids. They keep their marks under the new ones.
    private static let ids: [String: String] = Bundle.main.url(forResource: "legacy-ids", withExtension: "json", subdirectory: "data").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]

    /// The keys of these dictionaries are ids, not field names.
    private static let byId: Set<String> = ["marks", "tallies", "notes", "hints"]

    private static func convert(_ x: Any, free: Bool, key: String = "") -> Any {
        if let o = x as? [String: Any] {
            var r: [String: Any] = [:]
            for (k, v) in o { let n = free ? ids[k] ?? k : keys[k] ?? k; r[n] = convert(v, free: !free && byId.contains(n), key: n == "_0" ? key : n) }
            return r
        }
        if let l = x as? [Any] { return l.map { convert($0, free: false, key: key) } }
        if let s = x as? String {
            if key == "favorites" || key == "doneKeys" { return ids[s] ?? s }
            if key == "secret" { return ids["s/" + s].map { String($0.dropFirst(2)) } ?? s }
            if key == "origin" || key == "chapterOrigin" { return origins[s] ?? s }
            if key == "visibleKinds", let i = s.firstIndex(of: ":"), let t = types[String(s[s.index(after: i)...])] { return s[...i] + t }
        }
        return x
    }
}

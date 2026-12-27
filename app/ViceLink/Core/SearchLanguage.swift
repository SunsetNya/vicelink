import Foundation

/// What search needs to know about each language: words to skip, words that mean the same and how people say the time.
nonisolated struct SearchLanguage: Sendable {
    var stopWords: Set<String>
    /// Words people use for the same thing.
    var families: [[String]]
    /// Words that come with a time and say nothing else.
    var timeWords: Set<String>
    var missableWords: Set<String>
    var easyWords: String
    var codeWords: String

    static var current: SearchLanguage { AppContext.language == .english ? english : spanish }

    static let english = SearchLanguage(
        stopWords: ["the", "a", "an", "of", "and", "or", "in", "on", "at", "to", "is", "are", "it", "for", "with", "by", "my", "me", "i", "you", "your", "that", "this", "there", "where", "which", "what", "how", "do", "does", "can", "mystery", "secret", "secrets", "easter", "egg", "eggs", "gta"],
        families: [
            ["ufo", "ufos", "alien", "aliens", "extraterrestrial", "martian", "saucer"], ["bunker", "shelter", "vault"], ["president", "russo"], ["ghost", "ghosts", "spirit", "specter", "haunted", "apparition"],
            ["clock", "watch"], ["time", "portal", "past", "era"], ["travel", "trip", "teleport"], ["safe", "box", "strongbox", "chest", "combination"], ["hotel", "motel", "room"], ["pizzeria", "pizza"], ["tree", "trunk"],
            ["initials", "letters", "heart", "lovers"], ["killer", "murderer", "murder", "crime", "kill", "serial"], ["ship", "boat", "vessel", "yacht"], ["bigfoot", "skunk", "ape", "creature", "sasquatch"],
            ["car", "vehicle", "auto", "ride"], ["gun", "weapon", "pistol", "shotgun", "rifle"], ["easy", "quick", "fast"], ["miss", "missable", "missables", "lose"], ["broken", "smashed", "stopped", "burned", "burnt"],
            ["mermaid", "siren"], ["lighthouse", "beacon"], ["flamingo", "flamingos"], ["card", "cards"], ["jump", "jumps", "stunt", "stunts"], ["cocaine", "coke", "drug", "drugs"], ["movie", "film", "show", "reference"],
        ],
        timeWords: ["morning", "night", "afternoon", "evening", "am", "pm", "hour", "clock", "midnight", "noon", "show", "appear", "up"],
        missableWords: ["miss", "missable", "lose"], easyWords: "easy quick", codeWords: "code combination")

    static let spanish = SearchLanguage(
        stopWords: ["el", "la", "los", "las", "un", "una", "unos", "unas", "de", "del", "a", "al", "en", "y", "o", "que", "con", "por", "para", "se", "su", "sus", "lo", "le", "es", "son", "mi", "me", "como", "donde", "cual", "hay", "esta", "este", "esa", "ese", "the", "of", "and", "misterio", "secreto", "secretos", "easter", "egg", "eggs", "huevo", "pascua", "gta"],
        families: [
            ["ovni", "ovnis", "ufo", "extraterrestre", "extraterrestres", "alien", "aliens", "alienigena", "alienigenas", "marciano", "platillo"],
            ["bunker", "refugio", "bunquer"], ["presidente", "russo"], ["fantasma", "fantasmas", "espectro", "aparicion", "espiritu"],
            ["reloj", "relojes", "clock", "watch"], ["tiempo", "portal", "epoca", "pasado", "temporal"], ["viaje", "viajar", "teletransporte"],
            ["caja", "fuerte", "safe", "combinacion", "cofre"], ["hotel", "motel", "habitacion"], ["pizzeria", "pizza"], ["arbol", "tronco"],
            ["iniciales", "letras", "corazon", "enamorados"], ["asesino", "asesina", "asesinato", "crimen", "matar", "killer"], ["barco", "nave", "buque", "ship"],
            ["pie", "grande", "bigfoot", "skunk", "ape", "criatura"], ["carro", "coche", "auto", "vehiculo", "automovil"], ["pistola", "arma", "armas", "escopeta", "rifle"],
            ["facil", "faciles", "rapido", "rapidos"], ["perder", "perdible", "perdibles", "perderse"], ["roto", "rota", "destrozado", "destrozada", "quemado"],
            ["sirena", "mermaid"], ["faro", "lighthouse"], ["flamenco", "flamencos", "flamingo"], ["cartas", "carta", "cromos", "tarjetas", "card"],
            ["saltos", "salto", "acrobacia", "stunt"], ["cocaina", "coca", "droga", "drogas"], ["pelicula", "cine", "serie", "referencia"],
        ],
        timeWords: ["manana", "madrugada", "noche", "tarde", "hora", "medianoche", "mediodia"],
        missableWords: ["perder", "perdible", "perderse", "perdib"], easyWords: "facil rapido", codeWords: "codigo combinacion")

    /// Takes the plural off, which is enough to match what people type with what the guides say.
    func root(_ p: String) -> String {
        var s = p
        if stopWords.contains("the"), stopWords.contains("you") {
            if s.count > 4, s.hasSuffix("ies") { return String(s.dropLast(3)) + "y" }
            if s.count > 4, ["sses", "xes", "zes", "ches", "shes"].contains(where: s.hasSuffix) { s.removeLast(2) } else if s.count > 3, s.hasSuffix("s"), !s.hasSuffix("ss") { s.removeLast() }
            return s
        }
        if s.count > 5, s.hasSuffix("es"), let u = s.dropLast(2).last, !"aeiou".contains(u) { s.removeLast(2) } else if s.count > 4, s.hasSuffix("s") { s.removeLast() }
        return s
    }

    /// "at 3 in the morning", "11 pm", "a las 3 de la mañana", "03:00", "midnight". The text comes without accents or capitals.
    func clockTime(_ s: String) -> Int? {
        if s.contains("midnight") || s.contains("medianoche") { return 0 }
        if s.contains("mediodia") || s.wholeMatch(of: /.*\bnoon\b.*/) != nil { return 720 }
        let afternoon = ["pm", "p.m", "afternoon", "evening", "tarde", "noche"].contains { s.contains($0) } || s.contains("at night")
        var h = 0, m = 0
        if let x = s.firstMatch(of: /(\d{1,2}):(\d{2})/) { h = Int(x.1) ?? 0; m = Int(x.2) ?? 0 } else if let x = s.firstMatch(of: /\b(\d{1,2})\s*(?:am|pm|a\.m|p\.m|o.?clock|in the)\b/) { h = Int(x.1) ?? 0 } else if let x = s.firstMatch(of: /\b(?:at|las?|a las)\s+(\d{1,2})\b/) { h = Int(x.1) ?? 0 } else { return nil }
        if h < 12, afternoon { h += 12 } else if h == 12, s.contains("am") || s.contains("a.m") { h = 0 }
        return (h % 24) * 60 + m % 60
    }
}

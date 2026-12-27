import CoreGraphics
import Foundation
import Vision

/// Reads the game's progress screen from a screenshot or from a photo of the TV.
nonisolated struct Reading: Sendable, Hashable {
    struct Fact: Sendable, Hashable, Identifiable { var line: String; var value: Double; var total: Double?; var text: String; var confidence: Double; var id: String { line } }
    var percent: Double?
    var data: [Fact] = []
    var clockTime: Int?
    var seconds: Double?
    var rows: [String] = []
    /// Merges what several screenshots say and keeps the most reliable value for each line.
    mutating func merge(_ l: Reading) {
        percent = l.percent ?? percent
        clockTime = l.clockTime ?? clockTime
        seconds = l.seconds ?? seconds
        for d in l.data { if let k = data.firstIndex(where: { $0.line == d.line }) { if data[k].confidence < d.confidence || data[k].value < d.value { data[k] = d } } else { data.append(d) } }
    }
    var isEmptyReading: Bool { percent == nil && data.isEmpty && clockTime == nil && seconds == nil }
}

nonisolated enum ProgressReader {
    @concurrent
    static func read(_ image: CGImage, _ lines: [CompletionLine]) async throws -> Reading {
        var p = RecognizeTextRequest()
        p.recognitionLevel = .accurate
        p.usesLanguageCorrection = false
        p.recognitionLanguages = [Locale.Language(identifier: "es-ES"), Locale.Language(identifier: "en-US")]
        let o = try await p.perform(on: image)
        let chunks = o.compactMap { x -> (CGRect, String)? in x.topCandidates(1).first.map { (x.boundingBox.cgRect, $0.string) } }
        return interpret(rows(chunks), lines)
    }

    /// Puts everything at the same height in one row: the name on the left and the number on the right.
    static func rows(_ t: [(CGRect, String)]) -> [String] {
        var f: [(y: CGFloat, height: CGFloat, t: [(CGFloat, String)])] = []
        for (r, s) in t.sorted(by: { $0.0.midY > $1.0.midY }) {
            if let i = f.lastIndex(where: { abs($0.y - r.midY) < max($0.height, r.height) * 0.55 }) { f[i].t.append((r.minX, s)) } else { f.append((r.midY, r.height, [(r.minX, s)])) }
        }
        return f.map { $0.t.sorted { $0.0 < $1.0 }.map(\.1).joined(separator: "  ") }
    }

    static func interpret(_ rows: [String], _ lines: [CompletionLine]) -> Reading {
        var l = Reading(rows: rows), bests: [String: Reading.Fact] = [:]
        func keepBest(_ q: CompletionLine, _ v: Double, _ t: Double?, _ f: String, _ s: Double) { if (bests[q.id]?.confidence ?? 0) < s { bests[q.id] = .init(line: q.id, value: v, total: t, text: f, confidence: min(1, s)) } }
        for (i, f) in rows.enumerated() {
            let m = SearchEngine.normalize(f)
            // The total's row has "100%" in its name, so the last number is the one that counts. The story row has its own percentage.
            // In Spain's Spanish several rows are called "… al 100 %" with their count next to it (11 / 50): those carry on below.
            let hasCount = f.firstMatch(of: /\d\s*\$?\s*\/\s*\$?\s*\d/) != nil
            if !hasCount, let u = f.matches(of: /(\d{1,3}(?:[.,]\d{1,2})?)\s*%/).last, let v = Double(u.1.replacing(",", with: ".")), v <= 100 {
                let before = i > 0 ? SearchEngine.normalize(rows[i - 1]) : ""
                let story = m.contains("story") || m.contains("historia")
                let isTotal = !story && (m.firstMatch(of: /100\s*%/) != nil || before.contains("total progress") || before.contains("progreso total"))
                let figures = f.matches(of: /\d{1,3}(?:[.,]\d{1,2})?\s*%/).count
                if story, let q = lines.first(where: { $0.id == "story" }) { keepBest(q, v, 100, f, 1) } else if isTotal, figures > 1 || m.firstMatch(of: /100\s*%/) == nil { l.percent = v }
                continue
            }
            if l.clockTime == nil, let h = f.wholeMatch(of: /\s*(\d{1,2}):(\d{2})\s*(?i)(am|pm)?\s*/), let a = Int(h.1), let n = Int(h.2), a < 24, n < 60 {
                l.clockTime = ((h.3?.lowercased() == "pm" && a < 12 ? a + 12 : h.3?.lowercased() == "am" && a == 12 ? 0 : a) * 60) + n
                continue
            }
            if l.seconds == nil, ["time played", "tiempo jugado"].contains(where: m.contains), !["jason", "lucia", "together", "pareja", "junt"].contains(where: m.contains), let h = f.firstMatch(of: /(\d{1,4}):(\d{2}):(\d{2})/) {
                l.seconds = (Double(h.1) ?? 0) * 3600 + (Double(h.2) ?? 0) * 60 + (Double(h.3) ?? 0)
                continue
            }
            let row = f.replacing(/100\s*%/, with: "")
            guard let u = row.firstMatch(of: /\$?\s*(\d[\d.,\s]*?)\s*\$?\s*(?:\/|\bof\b|\bde\b)\s*\$?\s*(\d[\d.,\s]*)\$?/), let v = number(String(u.1)), let t = number(String(u.2)), t > 0, v <= t else { continue }
            let rest = row.replacingCharacters(in: u.range, with: " ")
            // A lone number at the bottom left is the cursor position. A number without a name is only accepted if the row above has a name and no number.
            let name: String
            if letterCount(rest) >= 4 { name = rest } else if i > 0, letterCount(rows[i - 1]) >= 6, rows[i - 1].firstMatch(of: /\d/) == nil { name = rows[i - 1] } else { continue }
            guard let (q, s) = lines.map({ ($0, similarity(name, t, $0)) }).max(by: { $0.1 < $1.1 }), s >= 0.55 else { continue }
            keepBest(q, v, t, f, s)
        }
        l.data = lines.compactMap { bests[$0.id] }
        return l
    }

    private static func letterCount(_ t: String) -> Int { t.count(where: \.isLetter) }

    static func number(_ t: String) -> Double? { Double(t.filter(\.isNumber)) }

    static func similarity(_ n: String, _ total: Double, _ q: CompletionLine) -> Double {
        let a = Set(SearchEngine.words(n, .spanish)).filter { Int($0) == nil }
        guard !a.isEmpty else { return 0 }
        func p(_ t: String) -> Double {
            let b = Set(SearchEngine.words(t, .spanish)).filter { Int($0) == nil }
            guard !b.isEmpty else { return 0 }
            let c = a.reduce(0.0) { s, w in s + (b.contains(w) ? 1 : b.contains { SearchEngine.distance(w, $0, cap: 2) <= (w.count > 6 ? 2 : w.count > 4 ? 1 : 0) } ? 0.8 : 0) }
            return 2 * c / Double(a.count + b.count)
        }
        let text = ([q.name, q.spanishName].compactMap { $0 } + q.texts).map(p).max() ?? 0
        // On the 100% screen the second number is what is required, not what exists.
        let figure = total == q.goal || total == q.total
        return text * 0.75 + (figure ? 0.3 : -0.15)
    }
}

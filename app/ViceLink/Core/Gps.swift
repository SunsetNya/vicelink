import Foundation

nonisolated struct RoadRoute: Sendable, Hashable {
    var points: [MapPoint]
    var meters: Double
    var seconds: Double
    /// Final stretches on foot, by boat or by air, when the road does not reach.
    var offRoadMeters: Double
    var distanceText: String { meters < 950 ? "\(Int((meters / 50).rounded() * 50)) m" : String(format: "%.1f km", locale: AppContext.locale, meters / 1000) }
}

/// Road routes with A* over Leonida's graph (app/Resources/map/graph.bin).
actor Gps {
    static let shared = Gps()
    private var x: [Float] = [], y: [Float] = [], start: [UInt32] = [], destination: [UInt32] = [], seg: [Float] = [], met: [Float] = []
    private var grid: [Int: [Int32]] = [:]
    private var loaded = false
    private static let vmax: Float = 38 / 32

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let u = Bundle.main.url(forResource: "graph", withExtension: "bin", subdirectory: "map"), let d = try? Data(contentsOf: u), d.count > 12, d.prefix(4) == Data("GRF1".utf8) else { return }
        d.withUnsafeBytes { b in
            let n = Int(b.loadUnaligned(fromByteOffset: 4, as: UInt32.self)), m = Int(b.loadUnaligned(fromByteOffset: 8, as: UInt32.self))
            guard d.count == 12 + n * 8 + (n + 1) * 4 + m * 12 else { return }
            var o = 12
            func read<T>(_ c: Int, _: T.Type) -> [T] {
                defer { o += c * MemoryLayout<T>.stride }
                return (0..<c).map { b.loadUnaligned(fromByteOffset: o + $0 * MemoryLayout<T>.stride, as: T.self) }
            }
            let xy = read(n * 2, Float.self)
            x = (0..<n).map { xy[$0 * 2] }
            y = (0..<n).map { xy[$0 * 2 + 1] }
            start = read(n + 1, UInt32.self)
            destination = read(m, UInt32.self)
            seg = read(m, Float.self)
            met = read(m, Float.self)
        }
        for i in x.indices { grid[Self.cell(x[i], y[i]), default: []].append(Int32(i)) }
    }

    private static func cell(_ x: Float, _ y: Float) -> Int { Int(x / 8) * 1000 + Int(y / 8) }

    private func nearest(_ p: MapPoint) -> (Int, Double)? {
        let cx = Int(p.x / 8), cy = Int(p.y / 8)
        var best: (Int, Double)?
        for r in 0...12 {
            for a in -r...r {
                for b in -r...r where max(abs(a), abs(b)) == r {
                    for i in grid[(cx + a) * 1000 + cy + b] ?? [] {
                        let d = hypot(Double(x[Int(i)]) - p.x, Double(y[Int(i)]) - p.y)
                        if d < (best?.1 ?? .infinity) { best = (Int(i), d) }
                    }
                }
            }
            if let m = best, m.1 <= Double(r) * 8 { return m }
        }
        return best
    }

    func route(from a: MapPoint, to b: MapPoint) -> RoadRoute? {
        load()
        guard let (na, da) = nearest(a), let (nb, db) = nearest(b) else { return nil }
        let straight = a.meters(to: b)
        // Very close, or far from any road: a straight line.
        if straight < 120 || (da + db) * 32 > straight * 1.4 { return RoadRoute(points: [a, b], meters: straight, seconds: straight / 6, offRoadMeters: straight) }
        var g = [Float](repeating: .infinity, count: x.count), isPrerequisite = [Int32](repeating: -1, count: x.count), arrival = [Float](repeating: 0, count: x.count)
        var queue = MinHeap()
        let tx = x[nb], ty = y[nb]
        func h(_ i: Int) -> Float { hypotf(x[i] - tx, y[i] - ty) / Self.vmax }
        g[na] = 0
        queue.meter(h(na), Int32(na))
        while let (f, u32) = queue.extract() {
            let u = Int(u32)
            if u == nb { break }
            if f > g[u] + h(u) + 0.01 { continue }
            for e in Int(start[u])..<Int(start[u + 1]) {
                let w = Int(destination[e]), t = g[u] + seg[e]
                if t < g[w] { g[w] = t; isPrerequisite[w] = Int32(u); arrival[w] = met[e]; queue.meter(t + h(w), Int32(w)) }
            }
        }
        guard g[nb].isFinite else { return RoadRoute(points: [a, b], meters: straight, seconds: straight / 20, offRoadMeters: straight) }
        var pts = [b], u = nb, m = 0.0
        while true {
            pts.append(MapPoint(x: Double(x[u]), y: Double(y[u])))
            if u == na { break }
            m += Double(arrival[u])
            u = Int(isPrerequisite[u])
        }
        pts.append(a)
        let outside = (da + db) * 32
        return RoadRoute(points: pts.reversed(), meters: m + outside, seconds: Double(g[nb]) + outside / 6, offRoadMeters: outside)
    }

    /// Joins several stops into a single line.
    func route(through stops: [MapPoint]) -> RoadRoute? {
        guard stops.count > 1 else { return nil }
        var r = RoadRoute(points: [], meters: 0, seconds: 0, offRoadMeters: 0)
        for (a, b) in zip(stops, stops.dropFirst()) {
            guard let t = route(from: a, to: b) else { continue }
            r.points += t.points
            r.meters += t.meters
            r.seconds += t.seconds
            r.offRoadMeters += t.offRoadMeters
        }
        return r.points.isEmpty ? nil : r
    }
}

private nonisolated struct MinHeap {
    private var v: [(Float, Int32)] = []
    mutating func meter(_ p: Float, _ n: Int32) {
        v.append((p, n))
        var i = v.count - 1
        while i > 0, v[(i - 1) / 2].0 > v[i].0 { v.swapAt(i, (i - 1) / 2); i = (i - 1) / 2 }
    }
    mutating func extract() -> (Float, Int32)? {
        guard let r = v.first else { return nil }
        let u = v.removeLast()
        if !v.isEmpty {
            v[0] = u
            var i = 0
            while true {
                let a = 2 * i + 1, b = a + 1
                var m = i
                if a < v.count, v[a].0 < v[m].0 { m = a }
                if b < v.count, v[b].0 < v[m].0 { m = b }
                if m == i { break }
                v.swapAt(i, m)
                i = m
            }
        }
        return r
    }
}

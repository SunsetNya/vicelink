import UIKit

/// Reads the map that ships inside the app directly (PMTiles format) and crops a piece of it.
/// The guide headers use this instead of building a whole map for each picture.
nonisolated final class TileReader: Sendable {
    static let night = TileReader("leonida-night")

    private struct DirectoryEntry: Sendable { var id: UInt64; var runLength: UInt64; var length: Int; var start: Int }
    private let data: Data
    private let root: [DirectoryEntry]
    private let leaves: Int, tiles: Int
    let zooms: ClosedRange<Int>

    private init?(_ n: String) {
        guard let u = Bundle.main.url(forResource: n, withExtension: "pmtiles", subdirectory: "tiles"), let d = try? Data(contentsOf: u, options: .mappedIfSafe), d.count > 127, d.prefix(7) == Data("PMTiles".utf8) else { return nil }
        func n64(_ o: Int) -> Int { Int(d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: UInt64.self) }) }
        data = d
        leaves = n64(40)
        tiles = n64(56)
        zooms = Int(d[100])...max(Int(d[100]), Int(d[101]))
        guard let r = Self.directory(d.subdata(in: n64(8)..<n64(8) + n64(16)), compressed: d[97] == 2) else { return nil }
        root = r
    }

    private static func directory(_ d: Data, compressed: Bool) -> [DirectoryEntry]? {
        var b = d
        if compressed {
            // A 10-byte gzip header with no extra fields: what follows is raw DEFLATE, which is what Foundation understands.
            guard d.count > 18, d[d.startIndex + 3] == 0, let x = try? (Data(d.dropFirst(10).dropLast(8)) as NSData).decompressed(using: .zlib) else { return nil }
            b = x as Data
        }
        let l = [UInt8](b)
        var p = 0
        func v() -> UInt64 {
            var r: UInt64 = 0, s: UInt64 = 0
            while p < l.count, s < 64 { let c = l[p]; p += 1; r |= UInt64(c & 127) << s; s += 7; if c < 128 { break } }
            return r
        }
        let n = Int(v())
        guard n > 0, n <= l.count else { return nil }
        var e = [DirectoryEntry](repeating: .init(id: 0, runLength: 0, length: 0, start: 0), count: n), a: UInt64 = 0
        for i in 0..<n { a += v(); e[i].id = a }
        for i in 0..<n { e[i].runLength = v() }
        for i in 0..<n { e[i].length = Int(v()) }
        for i in 0..<n { let x = Int(v()); e[i].start = x == 0 && i > 0 ? e[i - 1].start + e[i - 1].length : x - 1 }
        return e
    }

    /// The tile's number on the Hilbert curve, as the format requires.
    static func number(_ z: Int, _ x: Int, _ y: Int) -> UInt64 {
        var d: UInt64 = 0, x = x, y = y, s = z > 0 ? 1 << (z - 1) : 0
        while s > 0 {
            let rx = x & s != 0 ? 1 : 0, ry = y & s != 0 ? 1 : 0
            d += UInt64(s) * UInt64(s) * UInt64((3 * rx) ^ ry)
            x &= s - 1
            y &= s - 1
            if ry == 0 { if rx == 1 { x = s - 1 - x; y = s - 1 - y }; swap(&x, &y) }
            s >>= 1
        }
        return ((1 << UInt64(2 * z)) - 1) / 3 + d
    }

    func tile(_ z: Int, _ x: Int, _ y: Int) -> UIImage? {
        let i = Self.number(z, x, y)
        var dir = root
        for _ in 0..<4 {
            var a = 0, b = dir.count
            while a < b { let m = (a + b) / 2; if dir[m].id <= i { a = m + 1 } else { b = m } }
            guard a > 0 else { return nil }
            let e = dir[a - 1]
            if e.runLength > 0 { return i - e.id < e.runLength && tiles + e.start + e.length <= data.count ? UIImage(data: data.subdata(in: tiles + e.start..<tiles + e.start + e.length)) : nil }
            guard leaves + e.start + e.length <= data.count, let h = Self.directory(data.subdata(in: leaves + e.start..<leaves + e.start + e.length), compressed: data[97] == 2) else { return nil }
            dir = h
        }
        return nil
    }

    /// A piece of the map centred on a point, at the same scale the map would have at that zoom.
    @concurrent
    func crop(_ c: MapPoint, zoom: Double, meter t: CGSize, scale: CGFloat) async -> UIImage? {
        let z = min(zooms.upperBound, max(zooms.lowerBound, Int((zoom + 1).rounded(.up)))), side = MapPoint.world / Double(1 << z), perPoint = MapPoint.world / (512 * pow(2, zoom))
        let width = Double(t.width) * perPoint, height = Double(t.height) * perPoint, point = side / perPoint
        let x0 = c.x + MapPoint.margin - width / 2, y0 = c.y + MapPoint.margin - height / 2
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale
        f.opaque = true
        return UIGraphicsImageRenderer(size: t, format: f).image { g in
            UIColor(red: 9 / 255, green: 24 / 255, blue: 44 / 255, alpha: 1).setFill()
            g.fill(CGRect(origin: .zero, size: t))
            for x in Int(x0 / side)...Int((x0 + width) / side) {
                for y in Int(y0 / side)...Int((y0 + height) / side) {
                    // Half a point extra covers the seam between tiles.
                    tile(z, x, y)?.draw(in: CGRect(x: (Double(x) * side - x0) / perPoint, y: (Double(y) * side - y0) / perPoint, width: point + 0.5, height: point + 0.5))
                }
            }
        }
    }
}

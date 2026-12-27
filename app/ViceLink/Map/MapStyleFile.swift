import Foundation

/// The map style is written by tools/map_style.py and ships inside the app. This only fills in the paths on this iPhone.
nonisolated enum MapStyleFile {
    static func url(day: Bool) -> URL? { day ? dayStyle : nightStyle }
    private static let dayStyle = prepare("day"), nightStyle = prepare("night")

    private static func prepare(_ n: String) -> URL? {
        guard let u = Bundle.main.url(forResource: "style-" + n, withExtension: "json", subdirectory: "map"), let t = try? String(contentsOf: u, encoding: .utf8) else { return nil }
        let map = Bundle.main.bundleURL.appending(path: "map", directoryHint: .isDirectory).absoluteString, tiles = Bundle.main.bundleURL.appending(path: "tiles", directoryHint: .isDirectory).absoluteString
        let d = AppFiles.maps.appending(path: "style-" + n + ".json")
        do { try Data(t.replacing("MAP/", with: map).replacing("TILES/", with: tiles).utf8).write(to: d, options: .atomic) } catch { return nil }
        return d
    }
}

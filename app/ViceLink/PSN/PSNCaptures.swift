import Foundation
import Observation
import UIKit

/// Reads only the GTA VI screenshots the PS5 uploads to the cloud. You take the screenshot with the controller and the progress is recorded here.
@Observable
final class PSNCaptures {
    struct Change: Identifiable, Equatable { let id = UUID(); var lines: [String]; var percent: Double?; var date: Date; var before: SaveData; static func == (a: Change, b: Change) -> Bool { a.id == b.id } }
    private(set) var lastChange: Change?
    private(set) var looking = false
    private(set) var failure: String?
    private(set) var lastLook: Date?

    private nonisolated struct BulletList: Decodable { var ugcDocument: [Capture]? }
    private nonisolated struct Capture: Decodable, Sendable { var id: String; var ugcType: Int?; var conceptId: String?; var npCommId: String?; var sceTitleId: String?; var start: Double?; var cloudStatus: String?; var transcodeStatus: String?; var screenshotUrl: String? }
    private static let url = "/gameMediaService/v2/c2s/category/cloudMediaGallery/ugcType/all?includeTokenizedUrls=true&limit="

    /// With a session open it looks every half minute; otherwise, when the app opens.
    func look(_ c: GameContent, _ p: SaveGame, limit: Int = 12) async {
        guard p.onPlayStation, !looking, await PSNClient.shared.connected, p.data.settings.readCapturesEnabled else { return }
        looking = true
        defer { looking = false }
        do {
            let (d, h) = try await PSNClient.shared.data(PSNClient.mobileAPI + Self.url + "\(limit)")
            let every = try JSONDecoder().decode(BulletList.self, from: d).ugcDocument ?? []
            lastLook = .now
            failure = nil
            let fresh = every.filter { x in
                x.ugcType == 1 && (x.conceptId == "\(PSNSync.conceptID)" || x.npCommId == "NPWR21085_00" || x.sceTitleId?.hasPrefix("PPSA01547") == true) && x.cloudStatus != "error" && x.transcodeStatus != "error" && !p.data.readCaptures.contains(x.id)
            }
            guard !fresh.isEmpty else { return }
            let cookies = Self.cookies(h)
            var reading = Reading(), when = Date.distantPast
            for x in fresh.sorted(by: { ($0.start ?? 0) < ($1.start ?? 0) }) {
                guard let u = x.screenshotUrl.flatMap({ URL(string: $0) }), let i = try await Self.download(u, cookies) else { continue }
                p.data.readCaptures.insert(x.id)
                // When a trophy is earned the PS5 uploads a 4K screenshot: it is read at a size that does not fill the memory.
                guard let g = (i.size.width * i.scale > 2560 ? await i.byPreparingThumbnail(ofSize: CGSize(width: 2560, height: 2560 * i.size.height / i.size.width)) : i)?.cgImage, let l = try? await ProgressReader.read(g, c.completion), !l.data.isEmpty || l.percent != nil || l.seconds != nil else { continue }
                reading.merge(l)
                when = max(when, x.start.map { Date(timeIntervalSince1970: $0 / 1000) } ?? .now)
            }
            // The list of screenshots already read only keeps what may still be in the cloud.
            p.data.readCaptures.formIntersection(every.map(\.id))
            if !reading.isEmptyReading { apply(reading, when, c, p) }
        } catch { failure = error.localizedDescription }
    }

    private func apply(_ l: Reading, _ f: Date, _ c: GameContent, _ p: SaveGame) {
        let before = p.data, n = p.apply(l, date: f)
        guard !n.isEmpty || l.percent != nil else { return }
        lastChange = Change(lines: n.compactMap { c.completionById[$0]?.title }, percent: l.percent, date: f, before: before)
    }

    func undo(_ p: SaveGame) {
        guard let u = lastChange else { return }
        p.data.tallies = u.before.tallies
        p.data.gamePercent = u.before.gamePercent
        p.data.gameSeconds = u.before.gameSeconds
        lastChange = nil
    }

    func seen() { lastChange = nil }

    /// Permission to download each image comes in cookies, and the account's token is never sent to that server.
    private static func cookies(_ h: HTTPURLResponse) -> String {
        (h.value(forHTTPHeaderField: "Set-Cookie") ?? "").matches(of: /(CloudFront-[A-Za-z-]+)=([^;,\s]+)/).map { "\($0.1)=\($0.2)" }.joined(separator: "; ")
    }

    private static func download(_ u: URL, _ cookies: String) async throws -> UIImage? {
        var r = URLRequest(url: u)
        r.httpShouldHandleCookies = false
        if !cookies.isEmpty { r.setValue(cookies, forHTTPHeaderField: "Cookie") }
        let (d, h) = try await URLSession.shared.data(for: r)
        return (h as? HTTPURLResponse)?.statusCode == 200 ? UIImage(data: d) : nil
    }
}

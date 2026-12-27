import Foundation

/// The time inside the game. The user sets it once (or a screenshot reads it) and the app keeps counting.
///
/// By day, one in-game minute is 6 real seconds: two people have measured it. At night it runs faster. The only full-day measurement
/// averages 4.3 s between 20:31 and 9:38; the night rate is worked out from that, which is why the waits carry a margin.
nonisolated struct LeonidaClock: Codable, Hashable, Sendable {
    var baseMinute: Double
    var instant: Date
    var paused: Bool

    static let initial = LeonidaClock(baseMinute: 18 * 60, instant: .distantPast, paused: true)
    var isSet: Bool { instant != .distantPast }

    /// The fast stretch: from 22:30 to 4:30.
    static let night = (from: 1350.0, until: 270.0)
    /// How long a night minute lasts compared with a day one: 2.2 s against 6.
    static let nightWeight = 2.2 / 6
    /// How long a whole day lasts with those two rates, in real minutes.
    static let standardDay = (1080 + 360 * nightWeight) * 6 / 60

    /// Time accumulated since 0:00, counting each night minute with its weight.
    private static func accumulated(_ m: Double, _ w: Double) -> Double { min(m, night.until) * w + max(0, min(m, night.from) - night.until) + max(0, m - night.from) * w }
    private static func total(_ w: Double) -> Double { accumulated(1440, w) }
    private static func flipped(_ a: Double, _ w: Double) -> Double {
        let n = night.until * w, d = n + night.from - night.until
        return a <= n ? a / w : a <= d ? night.until + a - n : night.from + (a - d) / w
    }
    /// Real seconds in a daytime minute, depending on how long the day lasts.
    private static func seconds(_ day: Double) -> Double { day * 60 / total(nightWeight) }

    func minute(at now: Date = .now, day: Double) -> Double {
        guard isSet, !paused else { return baseMinute }
        let t = Self.total(Self.nightWeight), a = Self.accumulated(baseMinute, Self.nightWeight) + now.timeIntervalSince(instant) / Self.seconds(day)
        return Self.flipped(a.truncatingRemainder(dividingBy: t), Self.nightWeight).truncatingRemainder(dividingBy: 1440)
    }

    func text(at now: Date = .now, day: Double) -> String { Self.pattern(Int(minute(at: now, day: day))) }

    static func pattern(_ m: Int) -> String {
        let n = ((m % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", n / 60, n % 60)
    }

    private static func wait(from m: Double, to o: Double, day: Double, _ w: Double) -> TimeInterval {
        var d = accumulated(o, w) - accumulated(m, w)
        if d < 0 { d += total(w) }
        return d * seconds(day)
    }

    /// Real seconds left until an in-game time.
    func wait(until targetMinute: Int, at now: Date = .now, day: Double) -> TimeInterval { Self.wait(from: minute(at: now, day: day), to: Double(targetMinute), day: day, Self.nightWeight) }

    /// The least and the most that can be left: night at 1 second per minute, or at the same pace as the day.
    func margin(until o: Int, at now: Date = .now, day: Double) -> (short: TimeInterval, long: TimeInterval) {
        let m = minute(at: now, day: day)
        return (Self.wait(from: m, to: Double(o), day: day, 1.0 / 6), Self.wait(from: m, to: Double(o), day: day, 1))
    }

    /// Safehouse beds only skip to these times.
    static let beds = [1, 420, 750, 1080]

    /// The best nap before a given time: until when to sleep and how many real seconds would be left afterwards.
    func nap(until goal: Int, at now: Date = .now, day: Double) -> (bed: Int, wait: TimeInterval)? {
        let m = Int(minute(at: now, day: day)), missing = (goal - m + 1440) % 1440
        let c = Self.beds.map { ($0, (goal - $0 + 1440) % 1440) }.filter { $0.1 < missing }.min { $0.1 < $1.1 }
        guard let c else { return nil }
        let after = Self.wait(from: Double(c.0), to: Double(goal), day: day, Self.nightWeight)
        guard wait(until: goal, at: now, day: day) - after > 240 else { return nil }
        return (c.0, after)
    }

    mutating func put(_ minute: Double, now: Date = .now) {
        baseMinute = minute
        instant = now
        paused = false
    }

    mutating func pause(_ on: Bool, now: Date = .now, day: Double) {
        guard on != paused else { return }
        baseMinute = minute(at: now, day: day)
        instant = now
        paused = on
    }
}

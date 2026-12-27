import SwiftUI

/// Leonida's sky at the in-game time. The whole app takes its light from here: there are no decorative gradients.
struct SkyView: View, Animatable {
    var minute: Double
    var animatableData: Double { get { minute } set { minute = newValue } }

    private struct SkyStop { var m: Double; var c: [(Double, Double, Double)] }
    // top, middle, horizon
    private static let hours: [SkyStop] = [
        SkyStop(m: 0, c: [(0.02, 0.05, 0.11), (0.04, 0.10, 0.19), (0.07, 0.19, 0.29)]),
        SkyStop(m: 300, c: [(0.03, 0.08, 0.17), (0.12, 0.19, 0.32), (0.36, 0.28, 0.40)]),
        SkyStop(m: 380, c: [(0.09, 0.27, 0.42), (0.55, 0.52, 0.56), (1.00, 0.69, 0.51)]),
        SkyStop(m: 480, c: [(0.03, 0.36, 0.52), (0.22, 0.62, 0.68), (0.77, 0.90, 0.83)]),
        SkyStop(m: 900, c: [(0.02, 0.33, 0.50), (0.20, 0.61, 0.67), (0.80, 0.90, 0.80)]),
        SkyStop(m: 1110, c: [(0.05, 0.27, 0.42), (0.75, 0.46, 0.45), (1.00, 0.76, 0.44)]),
        SkyStop(m: 1200, c: [(0.06, 0.12, 0.27), (0.46, 0.23, 0.39), (0.98, 0.45, 0.38)]),
        SkyStop(m: 1290, c: [(0.03, 0.07, 0.16), (0.10, 0.13, 0.27), (0.30, 0.22, 0.36)]),
        SkyStop(m: 1440, c: [(0.02, 0.05, 0.11), (0.04, 0.10, 0.19), (0.07, 0.19, 0.29)]),
    ]

    static func colors(_ minute: Double) -> [Color] {
        let m = (minute.truncatingRemainder(dividingBy: 1440) + 1440).truncatingRemainder(dividingBy: 1440)
        let i = max(0, hours.lastIndex { $0.m <= m } ?? 0), a = hours[i], b = hours[min(i + 1, hours.count - 1)]
        let t = b.m > a.m ? (m - a.m) / (b.m - a.m) : 0, s = t * t * (3 - 2 * t)
        func blend(_ x: Double, _ y: Double) -> Double { x + (y - x) * s }
        return (0..<3).map { k in
            let x = a.c[k], y = b.c[k]
            return Color(.sRGB, red: blend(x.0, y.0), green: blend(x.1, y.1), blue: blend(x.2, y.2))
        }
    }

    static func isNight(_ m: Double) -> Bool { m < 350 || m > 1220 }

    var body: some View {
        let c = Self.colors(minute)
        ZStack {
            LinearGradient(stops: [.init(color: c[0], location: 0), .init(color: c[1], location: 0.55), .init(color: c[2], location: 1)], startPoint: .top, endPoint: .bottom)
            Canvas { g, t in
                if Self.isNight(minute) {
                    let v = minute > 720 ? min(1, (minute - 1220) / 70) : min(1, (350 - minute) / 70)
                    for i in 0..<70 {
                        let a = Self.random(i), b = Self.random(i + 500), r = 0.4 + Self.random(i + 900) * 0.9
                        g.fill(Path(ellipseIn: CGRect(x: a * t.width, y: b * b * t.height * 0.75, width: r * 2, height: r * 2)), with: .color(.white.opacity(v * (0.25 + 0.6 * Self.random(i + 300)))))
                    }
                }
                let day = (350.0...1220.0).contains(minute)
                let f = day ? (minute - 350) / 870 : ((minute < 350 ? minute + 1440 : minute) - 1220) / 570
                let p = CGPoint(x: t.width * (0.08 + 0.84 * f), y: t.height * (0.98 - 0.72 * sin(.pi * f)))
                let r: CGFloat = day ? 24 : 15
                var halo = g
                halo.addFilter(.blur(radius: day ? 26 : 14))
                halo.fill(Path(ellipseIn: CGRect(x: p.x - r * 2, y: p.y - r * 2, width: r * 4, height: r * 4)), with: .color((day ? Color(hex: "FFE2A6") : Color(hex: "CFE3F2")).opacity(day ? 0.55 : 0.28)))
                g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(day ? Color(hex: "FFF0CC") : Color(hex: "E8F1F7")))
            }
        }
    }

    private static func random(_ i: Int) -> Double { let v = sin(Double(i) * 12.9898) * 43758.5453; return v - v.rounded(.down) }
}

/// A number that fills up like the tide: the water rises to the percentage earned.
struct TideNumber: View {
    var value: Double
    var text: String
    var size: CGFloat = 92
    var color = Palette.coral
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var level = 0.0

    var body: some View {
        let letter = Text(text).font(.label(size, .black)).monospacedDigit().tracking(-size * 0.03)
        letter
            .foregroundStyle(.white.opacity(0.2))
            .overlay {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { t in
                    Wave(level: level, phase: reduceMotion ? 0 : t.date.timeIntervalSinceReferenceDate * 1.4)
                        .fill(LinearGradient(colors: [Palette.arena, color], startPoint: .top, endPoint: .bottom))
                }
                .mask(letter)
            }
            .onAppear { withAnimation(.spring(duration: 1.6, bounce: 0.12).delay(0.15)) { level = value } }
            .onChange(of: value) { withAnimation(.spring(duration: 1.2)) { level = value } }
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

struct Wave: Shape {
    var level: Double
    var phase: Double
    var animatableData: Double { get { level } set { level = newValue } }

    func path(in r: CGRect) -> Path {
        // Digits do not fill the whole height of their box: the travel is adjusted to their real height.
        let height = r.height * 0.72, base = r.maxY - r.height * 0.14
        let y0 = base - height * min(1, max(0, level)), a = level <= 0 || level >= 1 ? 0 : r.height * 0.018
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            for x in stride(from: r.minX, through: r.maxX, by: 3) { p.addLine(to: CGPoint(x: x, y: y0 + sin(x / 26 + phase) * a + sin(x / 11 - phase * 1.6) * a * 0.5)) }
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

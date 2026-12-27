import SwiftUI

/// Shows the trophies just earned, one after another, and closes their guide.
struct TrophyCelebrations: View {
    @Environment(PSNSync.self) private var psn
    @Environment(SaveGame.self) private var save
    var body: some View {
        ZStack {
            if let t = psn.newTrophies.first {
                TrophyCelebration(trophy: t) {
                    withAnimation(.easeOut(duration: 0.3)) {
                        psn.celebrated(t)
                        if let f = t.guideID { save.drop(.trophy(f)) }
                    }
                }
                .id(t.id)
                .transition(.opacity)
            }
        }
    }
}

/// When a trophy is really earned.
struct TrophyCelebration: View {
    var trophy: PSNTrophy
    var onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0

    var body: some View {
        ZStack {
            Palette.backdrop.opacity(0.93).ignoresSafeArea()
            VStack(spacing: 24) {
                TrophyBadge(metal: trophy.kind, icon: trophy.icon, earned: true, side: 136)
                    .shadow(color: trophy.kind.colors[1].opacity(0.6), radius: 34)
                    .rotation3DEffect(.degrees(reduceMotion || phase > 0 ? 0 : -200), axis: (0, 1, 0), perspective: 0.5)
                    .scaleEffect(phase > 0 ? 1 : 0.35)
                    // The rays are wider than the screen: as a background they come out of the badge and take up no room. On their own they stretched everything else and the name was cut off.
                    .background {
                        TimelineView(.animation(paused: reduceMotion)) { t in
                            Rays(rotation: reduceMotion ? 0 : t.date.timeIntervalSinceReferenceDate * 0.12).fill(RadialGradient(colors: [trophy.kind.colors[0].opacity(0.34), .clear], center: .center, startRadius: 40, endRadius: 330))
                        }
                        .frame(width: 680, height: 680)
                        .scaleEffect(phase > 0 ? 1 : 0.3)
                        .opacity(phase > 0 ? 1 : 0)
                    }
                VStack(spacing: 10) {
                    Text(trophy.kind.label).font(.subheadline.weight(.semibold)).foregroundStyle(trophy.kind.gradient)
                    Text(trophy.name).font(.label(26, .black)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6).accessibilityIdentifier("earned-trophy")
                    if let d = trophy.detail { Text(d).foregroundStyle(Palette.muted).multilineTextAlignment(.center) }
                    if let r = trophy.rarity { Text(loc("Only \(r, format: .number.precision(.fractionLength(1)))% have it")).font(.datum).foregroundStyle(Palette.gold) }
                }
                .opacity(phase > 1 ? 1 : 0)
                .offset(y: phase > 1 ? 0 : 24)
            }
            .frame(maxWidth: 420)
            .padding(28)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onClose)
        .task {
            withAnimation(.spring(duration: 0.85, bounce: 0.34)) { phase = 1 }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 420))
            withAnimation(.spring(duration: 0.6)) { phase = 2 }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { onClose() }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: phase) { _, n in n == 1 }
        .sensoryFeedback(.success, trigger: phase) { _, n in n == 2 }
        .accessibilityAddTraits(.isModal)
    }
}

private struct Rays: Shape {
    var rotation: Double
    func path(in r: CGRect) -> Path {
        Path { p in
            let c = CGPoint(x: r.midX, y: r.midY), l = r.width / 2
            for i in 0..<14 {
                let a = rotation + Double(i) / 14 * 2 * .pi, d = i.isMultiple(of: 2) ? 0.10 : 0.055
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + cos(a - d) * l, y: c.y + sin(a - d) * l))
                p.addLine(to: CGPoint(x: c.x + cos(a + d) * l, y: c.y + sin(a + d) * l))
                p.closeSubpath()
            }
        }
    }
}

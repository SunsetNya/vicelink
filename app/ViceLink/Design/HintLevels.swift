import SwiftUI

enum HintLevel: Int, CaseIterable, Identifiable {
    case hint = 1, guidance, location, solution
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .hint: loc("Hint")
        case .guidance: loc("Guidance")
        case .location: loc("Location")
        case .solution: loc("Solution")
        }
    }
    var explanation: String {
        switch self {
        case .hint: loc("Just a nudge. You work it out.")
        case .guidance: loc("The area and the conditions, without the exact spot.")
        case .location: loc("The spot on the map and what you need.")
        case .solution: loc("Every step and every code.")
        }
    }
    var buttonTitle: String {
        switch self {
        case .hint: loc("Show a hint")
        case .guidance: loc("I need guidance")
        case .location: loc("Show me where")
        case .solution: loc("Show the solution")
        }
    }
}

/// Uncovers the help little by little. It never shows a level nobody asked for.
struct RevealView<C: View>: View {
    var level: Int
    var onSwitch: (Int) -> Void
    @ViewBuilder var content: (HintLevel) -> C

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 6) {
                ForEach(HintLevel.allCases) { n in
                    Capsule().fill(n.rawValue <= level ? Palette.coral : .white.opacity(0.14)).frame(height: 4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(loc("Help level \(level) of 4"))
            ForEach(HintLevel.allCases.filter { $0.rawValue <= level }) { n in
                VStack(alignment: .leading, spacing: 8) {
                    Text(n.name).font(.caption.weight(.bold)).foregroundStyle(Palette.coral)
                    content(n)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            HStack {
                if let s = HintLevel(rawValue: level + 1) {
                    Button { withAnimation(.spring(duration: 0.45)) { onSwitch(s.rawValue) } } label: { Label(s.buttonTitle, systemImage: "eye").font(.subheadline.weight(.semibold)).padding(.horizontal, 4) }.buttonStyle(.glass)
                }
                Spacer()
                if level > 1 { Button(loc("Cover it again")) { withAnimation { onSwitch(1) } }.font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: level)
    }
}

struct CodeBadge: View {
    var code: Code
    @State private var copied = false
    var body: some View {
        Button { UIPasteboard.general.string = code.value; copied.toggle() } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(code.what).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                Text(code.value).font(.system(.title2, design: .monospaced, weight: .bold)).foregroundStyle(Palette.gold).minimumScaleFactor(0.5).lineLimit(2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.07), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityHint(loc("Copies the code"))
    }
}

struct SpotRow: View {
    var spot: Spot
    var onOpen: () -> Void
    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: spot.indoors == true ? "door.left.hand.open" : "mappin.and.ellipse").foregroundStyle(Palette.turquoise).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(spot.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    if let n = spot.note ?? (spot.precision == "area" ? loc("Approximate area") : nil) { Text(n).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                }
                Spacer()
                Image(systemName: "map").font(.footnote).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
            .padding(.vertical, 7)
        }
        .buttonStyle(.plain)
        .accessibilityHint(loc("Opens the place on the map"))
    }
}

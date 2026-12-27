import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct Widgets: WidgetBundle {
    var body: some Widget { LiveSessionWidget() }
}

private let coral = Color(.sRGB, red: 1, green: 0.435, blue: 0.459)
private let ink = Color(.sRGB, red: 0.03, green: 0.075, blue: 0.12)
private let gold = Color(.sRGB, red: 0.95, green: 0.745, blue: 0.384)

struct LiveSessionWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ActiveSession.self) { c in
            let _ = AppContext.use(c.state.language, .playstation)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(c.state.goal).font(.subheadline.weight(.bold)).lineLimit(1)
                    Spacer()
                    Text(loc("\(c.state.number) of \(c.state.total)")).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(coral)
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.state.step).font(.callout.weight(.medium)).lineLimit(3).minimumScaleFactor(0.85)
                        if let k = c.state.code { Text(k).font(.system(.title3, design: .monospaced, weight: .heavy)).foregroundStyle(gold) }
                    }
                    Spacer(minLength: 0)
                    StepControls(status: c.state)
                }
            }
            .padding(16)
            .foregroundStyle(.white)
            .activityBackgroundTint(ink.opacity(0.85))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "vicelink://companion"))
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "gamecontroller.fill").foregroundStyle(coral).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.center) { Text(c.state.goal).font(.subheadline.weight(.bold)).lineLimit(1) }
                DynamicIslandExpandedRegion(.trailing) { Text("\(c.state.number)/\(c.state.total)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(coral).padding(.trailing, 6) }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) { Text(c.state.step).font(.footnote).lineLimit(3); if let k = c.state.code { Text(k).font(.system(.headline, design: .monospaced)).foregroundStyle(gold) } }
                        Spacer(minLength: 0)
                        StepControls(status: c.state)
                    }
                }
            } compactLeading: {
                Image(systemName: "gamecontroller.fill").foregroundStyle(coral)
            } compactTrailing: {
                Text("\(c.state.number)/\(c.state.total)").font(.caption2.weight(.bold).monospacedDigit())
            } minimal: {
                Text("\(c.state.number)").font(.caption2.weight(.bold).monospacedDigit()).foregroundStyle(coral)
            }
            .widgetURL(URL(string: "vicelink://companion"))
        }
    }
}

private struct StepControls: View {
    var status: ActiveSession.ContentState
    var body: some View {
        HStack(spacing: 8) {
            if status.number > 1 { Button(intent: ChangeStepIntent(-1)) { Image(systemName: "chevron.left").font(.body.bold()).frame(width: 40, height: 44) }.buttonStyle(.plain).background(.white.opacity(0.14), in: .capsule).accessibilityLabel(loc("Previous step")) }
            if status.number < status.total { Button(intent: ChangeStepIntent(1)) { Image(systemName: "chevron.right").font(.body.bold()).frame(width: 52, height: 44) }.buttonStyle(.plain).background(coral, in: .capsule).accessibilityLabel(loc("Next step")) }
        }
    }
}

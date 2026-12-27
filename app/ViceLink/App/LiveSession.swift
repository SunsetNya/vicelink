import ActivityKit
import AppIntents
import Foundation
import UIKit
import UniformTypeIdentifiers

/// Keeps the Lock Screen in step with companion mode.
enum LiveSession {
    private static var activity: Activity<ActiveSession>?

    static func status(_ c: GameContent, _ p: SaveGame) -> ActiveSession.ContentState? {
        guard c.ready, let a = p.activeGoal, p.openPlaySession != nil else { return nil }
        let l = Walkthrough.steps(a.goal, c, p)
        guard !l.isEmpty else { return nil }
        let i = min(a.step, l.count - 1), t: String = switch a.goal {
        case .trophy(let i): c.trophyById[i]?.name ?? ""
        case .secret(let i): c.secretById[i]?.visible(p) ?? ""
        case .place(let i): c.placeById[i]?.n ?? ""
        case .completion(let i): c.completionById[i]?.title ?? ""
        }
        return .init(goal: t, step: String(GuideText.plain(l[i].text).prefix(260)), number: i + 1, total: l.count, code: l[i].codes.first?.value, language: AppContext.language)
    }

    static func put(_ e: ActiveSession.ContentState?) {
        Task {
            guard let e else {
                for x in Activity<ActiveSession>.activities { await x.end(nil, dismissalPolicy: .immediate) }
                activity = nil
                return
            }
            let c = ActivityContent(state: e, staleDate: .now.addingTimeInterval(3 * 3600))
            if activity == nil { activity = Activity<ActiveSession>.activities.first }
            if let a = activity, a.activityState == .active { await a.update(c) } else if ActivityAuthorizationInfo().areActivitiesEnabled { activity = try? Activity.request(attributes: ActiveSession(), content: c) }
        }
    }

    /// From the Lock Screen buttons, with the app closed or in the background.
    static func moveStep(_ d: Int) async {
        if !AppModel.content.ready { await AppModel.content.load() }
        guard Walkthrough.moveStep(d, AppModel.content, AppModel.save) else { return }
        if let e = status(AppModel.content, AppModel.save) { for x in Activity<ActiveSession>.activities { await x.update(ActivityContent(state: e, staleDate: nil)) } }
        await AppModel.save.saveNow()
    }
}

struct ReadScreenshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Read progress from a screenshot"
    static let description = IntentDescription("Recognises GTA VI's progress screen and records it in ViceLink.")
    @Parameter(title: "Image", supportedContentTypes: [.image]) var image: IntentFile

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        if !AppModel.content.ready { await AppModel.content.load() }
        guard let i = UIImage(data: image.data)?.cgImage else { return .result(dialog: say(loc("The image could not be opened."))) }
        let l = try await ProgressReader.read(i, AppModel.content.completion)
        guard !l.data.isEmpty || l.percent != nil else { return .result(dialog: say(loc("That was not the progress screen."))) }
        let n = AppModel.save.apply(l, date: .now)
        await AppModel.save.saveNow()
        return .result(dialog: say(loc("Recorded: \(n.count) requirements changed.")))
    }
}

private func say(_ s: String) -> IntentDialog { IntentDialog(stringLiteral: s) }

struct ViceLinkShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ReadScreenshotIntent(), phrases: ["Read a screenshot in \(.applicationName)"], shortTitle: "Read screenshot", systemImageName: "text.viewfinder")
    }
}

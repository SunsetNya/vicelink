import ActivityKit
import AppIntents

/// What the Lock Screen and the Dynamic Island show while playing.
nonisolated struct ActiveSession: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var goal: String
        var step: String
        var number: Int
        var total: Int
        var code: String?
        /// The extension cannot see the language chosen in the app.
        var language: AppLanguage
    }
}

nonisolated struct ChangeStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Change step"
    static let isDiscoverable = false
    @Parameter(title: "Direction") var direction: Int
    init() { direction = 1 }
    init(_ d: Int) { direction = d }

    func perform() async throws -> some IntentResult {
        #if !WIDGET
        await LiveSession.moveStep(direction)
        #endif
        return .result()
    }
}

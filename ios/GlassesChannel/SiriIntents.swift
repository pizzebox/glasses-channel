import AppIntents

/// "Hey Siri, ask Glasses Channel" (or a Shortcut the user names "Claude"): Siri asks
/// for the question through the glasses, the app sends it to the PC with a glasses photo, and
/// Siri says Claude's reply. Works with the phone locked in a pocket.
struct AskClaudeIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Claude"
    static let description = IntentDescription("Ask Claude Code on your computer a question, with a photo taken by the glasses.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Question", requestValueDialog: IntentDialog("What's your question?"))
    var question: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = await Assistant.shared.askFromSiri(question)
        return .result(dialog: "\(answer)")
    }
}

/// Hands-free listening goes to sleep to save the glasses' battery; this starts it again.
struct WakeClaudeIntent: AppIntent {
    static let title: LocalizedStringResource = "Wake Claude"
    static let description = IntentDescription("Starts hands-free listening on the glasses again after standby.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(await Assistant.shared.wakeFromSiri())")
    }
}

struct GlassesShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskClaudeIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Ask \(.applicationName) a question",
            ],
            shortTitle: "Ask Claude",
            systemImageName: "eyeglasses"
        )
        AppShortcut(
            intent: WakeClaudeIntent(),
            phrases: ["Wake \(.applicationName)"],
            shortTitle: "Wake Claude",
            systemImageName: "ear"
        )
    }
}

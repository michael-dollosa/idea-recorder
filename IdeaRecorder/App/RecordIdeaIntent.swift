import AppIntents

/// Starts a voice idea from Siri, Spotlight, Shortcuts, or the Action button.
struct RecordIdeaIntent: AppIntent {
    static let title: LocalizedStringResource = "Record Idea"
    static let description = IntentDescription("Opens the app and starts listening for a new idea.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.capture = .voice
        return .result()
    }
}

struct IdeaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordIdeaIntent(),
            phrases: ["Record an idea in \(.applicationName)", "New idea in \(.applicationName)"],
            shortTitle: "Record Idea",
            systemImageName: "mic"
        )
    }
}

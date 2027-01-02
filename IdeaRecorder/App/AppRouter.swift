import Observation

import Foundation

enum AppTab: Hashable { case dashboard, ideas, reminders, settings }

/// How the capture sheet should open.
enum CaptureMode: String, Identifiable {
    case text, voice
    var id: String { rawValue }
}

@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    var tab: AppTab = .dashboard
    var capture: CaptureMode?
    var ideasPath: [Idea] = []
    /// Set by a notification; the root view finds the idea and shows it.
    var ideaToOpen: UUID?

    func show(_ idea: Idea) {
        capture = nil
        tab = .ideas
        ideasPath = [idea]
    }
}

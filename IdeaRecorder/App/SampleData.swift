#if DEBUG
import Foundation
import SwiftData

/// Made-up content for UI tests and screenshots. Left out of release builds.
/// Start the app with `-sample-data` to use it; nothing is saved to disk.
enum SampleData {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-sample-data") }

    /// Fresh settings on every launch. `-dark` starts with the dark theme chosen.
    static func defaults() -> UserDefaults {
        let name = "sample-data"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        if ProcessInfo.processInfo.arguments.contains("-dark") {
            defaults.set(AppTheme.dark.rawValue, forKey: AppTheme.key)
        }
        return defaults
    }

    @MainActor
    static func fill(_ context: ModelContext) {
        let items: [(Int, String, String, IdeaCategory, [String])] = [
            (0, "Neighborhood tool library", "A shared shed where neighbors borrow tools instead of buying them.", .business, ["Ask five neighbors what they’d borrow", "List tools I can lend"]),
            (1, "Recipe cards from photos", "Turn photos of handwritten family recipes into clean cards.", .product, ["Collect ten sample photos"]),
            (1, "Short story about a lighthouse", "A keeper finds that the light answers back.", .creative, ["Write the opening page"]),
            (3, "Weekly demo hour", "Give the team one relaxed hour to show unfinished work.", .work, ["Suggest it on Monday"]),
            (4, "Plant watering helper", "A small display that shows which plants need water.", .product, []),
            (6, "Learn bookbinding", "Make one simple notebook by hand.", .learning, ["Find a beginner class"]),
            (9, "Block party swap table", "A table where people leave and take things they no longer need.", .personal, []),
        ]
        for (daysAgo, title, summary, category, steps) in items {
            let idea = Idea(text: summary, source: daysAgo.isMultiple(of: 2) ? .text : .voice,
                            createdAt: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now)
            context.insert(idea)
            idea.apply(IdeaDraft(title: title, summary: summary, category: category, tags: [],
                                 nextSteps: steps, openQuestions: [], reminder: nil))
            if daysAgo == 0 || daysAgo == 3 {
                idea.reminders.append(IdeaReminder(title: steps[0], dueDate: .now.addingTimeInterval(Double(daysAgo + 1) * 86_400)))
            }
        }
        try? context.save()
    }
}

struct SampleIntelligence: IdeaIntelligence {
    var availability: IntelligenceAvailability { .available }

    func structure(_ text: String) async throws -> IdeaDraft {
        IdeaDraft(
            title: "Lunch walk club",
            summary: "A weekly walk at lunch so people from different teams can meet.",
            category: .work,
            tags: ["wellbeing", "team"],
            nextSteps: ["Pick a 30 minute route", "Invite three people"],
            openQuestions: ["Which day suits most people?"],
            reminder: .init(title: "Invite people to the walk", date: .now.addingTimeInterval(86_400))
        )
    }

    func insight(for ideas: [IdeaDigest]) async throws -> IdeaInsight {
        IdeaInsight(
            headline: "You like bringing people together",
            detail: "Several recent ideas help neighbors or teammates share things and time.",
            themes: ["sharing", "community", "making things"],
            focusIdeaID: ideas.first?.id,
            focusReason: "It’s specific, and your first step is a quick chat."
        )
    }
}
#endif

import Foundation

/// What Apple Intelligence understood from one idea.
struct IdeaDraft: Sendable, Equatable {
    struct Reminder: Sendable, Equatable {
        var title: String
        var date: Date
    }

    var title: String
    var summary: String
    var category: IdeaCategory
    var tags: [String]
    var nextSteps: [String]
    var openQuestions: [String]
    var reminder: Reminder?
}

/// The short version of an idea that goes into a dashboard insight.
struct IdeaDigest: Sendable, Equatable, Codable {
    var id: UUID
    var title: String
    var summary: String
}

/// What Apple Intelligence noticed across recent ideas.
struct IdeaInsight: Sendable, Equatable, Codable {
    var headline: String
    var detail: String
    var themes: [String]
    /// The idea worth picking up next, and why.
    var focusIdeaID: UUID?
    var focusReason: String
}

enum IntelligenceAvailability: Sendable, Equatable {
    case available
    case notEnabled
    case preparing
    case unsupported
}

protocol IdeaIntelligence: Sendable {
    var availability: IntelligenceAvailability { get }
    func structure(_ text: String) async throws -> IdeaDraft
    func insight(for ideas: [IdeaDigest]) async throws -> IdeaInsight
}

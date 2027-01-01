import Foundation
import SwiftData

@Model
final class Idea {
    enum Source: String, Codable { case text, voice }

    /// Where the idea is in the "understand and structure" step.
    enum Status: String, Codable {
        /// Saved, but not organized yet. Picked up again on the next launch.
        case pending
        case structured
        /// The model declined or failed. Only retried when the person asks.
        case failed
    }

    @Attribute(.unique) var id: UUID
    /// Exactly what the person typed or said. Never changed by the model.
    var originalText: String
    var title: String
    var summary: String
    var tags: [String]
    var openQuestions: [String]
    var createdAt: Date
    var isPinned: Bool
    var suggestedReminderTitle: String?
    var suggestedReminderDate: Date?

    private var categoryRaw: String
    private var sourceRaw: String
    private var statusRaw: String

    @Relationship(deleteRule: .cascade, inverse: \IdeaStep.idea) var steps: [IdeaStep]
    @Relationship(deleteRule: .cascade, inverse: \IdeaReminder.idea) var reminders: [IdeaReminder]

    init(text: String, source: Source, createdAt: Date = .now) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        id = UUID()
        originalText = text
        title = Self.provisionalTitle(for: text)
        summary = ""
        tags = []
        openQuestions = []
        self.createdAt = createdAt
        isPinned = false
        categoryRaw = IdeaCategory.other.rawValue
        sourceRaw = source.rawValue
        statusRaw = Status.pending.rawValue
        steps = []
        reminders = []
    }

    var category: IdeaCategory {
        get { IdeaCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var source: Source { Source(rawValue: sourceRaw) ?? .text }

    var status: Status {
        get { Status(rawValue: statusRaw) ?? .pending }
        set { statusRaw = newValue.rawValue }
    }

    var orderedSteps: [IdeaStep] { steps.sorted { $0.order < $1.order } }

    /// True once the model is gone from the store, so open screens can stop reading it.
    var isRemoved: Bool { isDeleted || modelContext == nil }

    /// Replaces the organized fields with a draft. The original text and any
    /// reminders the person already set are left alone.
    func apply(_ draft: IdeaDraft) {
        if !draft.title.isEmpty { title = draft.title }
        summary = draft.summary
        category = draft.category
        tags = draft.tags
        openQuestions = draft.openQuestions
        suggestedReminderTitle = draft.reminder?.title
        suggestedReminderDate = draft.reminder?.date

        let old = steps
        steps = []
        old.forEach { modelContext?.delete($0) }
        steps = draft.nextSteps.enumerated().map { IdeaStep(text: $1, order: $0) }
        status = .structured
    }

    /// A readable title until Apple Intelligence writes a better one.
    static func provisionalTitle(for text: String, limit: Int = 60) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard line.count > limit else { return line }
        let cut = line.prefix(limit)
        // Cut at a word boundary where there is one.
        let end = cut.lastIndex(of: " ") ?? cut.endIndex
        return cut[..<end] + "…"
    }
}

@Model
final class IdeaStep {
    var text: String
    var isDone: Bool
    var order: Int
    var idea: Idea?

    init(text: String, order: Int) {
        self.text = text
        self.order = order
        isDone = false
    }
}

@Model
final class IdeaReminder {
    /// Also the identifier of the matching notification request.
    @Attribute(.unique) var id: UUID
    var title: String
    var dueDate: Date
    var isDone: Bool
    var idea: Idea?

    init(title: String, dueDate: Date) {
        id = UUID()
        self.title = title
        self.dueDate = dueDate
        isDone = false
    }
}

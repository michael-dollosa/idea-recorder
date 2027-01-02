import Foundation
import Observation
import SwiftData

/// Runs ideas through Apple Intelligence and keeps the dashboard insight fresh.
@MainActor
@Observable
final class IdeaProcessor {
    static let minimumIdeasForInsight = 3
    private static let insightWindow = 12
    private static let insightKey = "dashboard.insight"

    private(set) var availability: IntelligenceAvailability
    private(set) var insight: IdeaInsight?
    private(set) var isGeneratingInsight = false
    private(set) var insightFailed = false
    private var processing: Set<UUID> = []

    @ObservationIgnored private let intelligence: any IdeaIntelligence
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var insightSource: [IdeaDigest] = []
    /// A newer request replaces one that's still running.
    @ObservationIgnored private var insightAttempt = 0

    private struct SavedInsight: Codable {
        var insight: IdeaInsight
        var source: [IdeaDigest]
    }

    init(intelligence: any IdeaIntelligence, defaults: UserDefaults = .standard) {
        self.intelligence = intelligence
        self.defaults = defaults
        availability = intelligence.availability
        if let data = defaults.data(forKey: Self.insightKey),
           let saved = try? JSONDecoder().decode(SavedInsight.self, from: data) {
            insight = saved.insight
            insightSource = saved.source
        }
    }

    func isProcessing(_ idea: Idea) -> Bool { processing.contains(idea.id) }

    /// Apple Intelligence can be turned on or finish downloading at any time.
    func refreshAvailability() { availability = intelligence.availability }

    /// Organizes one idea. The idea is already saved, so a failure loses nothing.
    func process(_ idea: Idea) async {
        refreshAvailability()
        let id = idea.id
        guard availability == .available, processing.insert(id).inserted else { return }
        defer { processing.remove(id) }

        do {
            let draft = try await intelligence.structure(idea.originalText)
            guard !idea.isRemoved else { return }
            idea.apply(draft)
        } catch is CancellationError {
            return // Still pending, so it's picked up again later.
        } catch {
            guard !idea.isRemoved else { return }
            idea.status = .failed
        }
        try? idea.modelContext?.save()
    }

    /// Organizes ideas saved while Apple Intelligence wasn't available.
    func processPending(in context: ModelContext) async {
        refreshAvailability()
        guard availability == .available,
              let ideas = try? context.fetch(FetchDescriptor<Idea>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
        else { return }
        for idea in ideas where !idea.isRemoved && idea.status == .pending {
            await process(idea)
        }
    }

    /// Writes a new insight when the recent ideas changed, or when forced.
    func refreshInsight(for ideas: [Idea], force: Bool = false) async {
        let source = ideas
            .filter { $0.status == .structured }
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(Self.insightWindow)
            .map { IdeaDigest(id: $0.id, title: $0.title, summary: $0.summary) }

        guard source.count >= Self.minimumIdeasForInsight else {
            insight = nil
            insightSource = []
            defaults.removeObject(forKey: Self.insightKey)
            return
        }
        refreshAvailability()
        guard availability == .available, force || source != insightSource else { return }

        insightAttempt += 1
        let current = insightAttempt
        isGeneratingInsight = true
        insightFailed = false
        defer { if current == insightAttempt { isGeneratingInsight = false } }
        do {
            let result = try await intelligence.insight(for: source)
            guard current == insightAttempt else { return }
            insight = result
            insightSource = source
            defaults.set(try JSONEncoder().encode(SavedInsight(insight: result, source: source)), forKey: Self.insightKey)
        } catch {
            guard current == insightAttempt, !Task.isCancelled else { return }
            insightFailed = true
        }
    }
}

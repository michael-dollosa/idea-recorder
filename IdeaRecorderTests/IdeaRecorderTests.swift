import Foundation
import SwiftData
import Testing
import UIKit
@testable import IdeaRecorder

struct IdeaStatsTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func stats(daysAgo: [Int], now: Date) -> IdeaStats {
        IdeaStats(entries: daysAgo.map {
            .init(createdAt: calendar.date(byAdding: .day, value: -$0, to: now)!, category: .work, openSteps: 1)
        }, now: now, calendar: calendar)
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    @Test func countsThisWeekAndTheWeekBefore() {
        let s = stats(daysAgo: [0, 0, 6, 7, 13, 14], now: date(2026, 6, 15))
        #expect(s.lastSevenDays == 3)
        #expect(s.previousSevenDays == 2)
        #expect(s.openSteps == 6)
        #expect(s.days.count == 14)
        #expect(s.days.last?.count == 2)
    }

    @Test(arguments: [([0, 1, 2], 3), ([1, 2], 2), ([2, 3], 0), ([], 0), ([0, 2], 1)])
    func streak(daysAgo: [Int], expected: Int) {
        #expect(stats(daysAgo: daysAgo, now: date(2026, 6, 15)).streak == expected)
    }

    @Test func streakSurvivesDaylightSavingChange() {
        #expect(stats(daysAgo: [0, 1, 2, 3], now: date(2026, 3, 9)).streak == 4)
    }

    @Test func sortsCategoriesByCount() {
        let now = date(2026, 6, 15)
        let s = IdeaStats(entries: [IdeaCategory.work, .creative, .creative].map {
            .init(createdAt: now, category: $0, openSteps: 0)
        }, now: now, calendar: calendar)
        #expect(s.categories.map(\.category) == [.creative, .work])
    }
}

struct DraftTests {
    private func generated(phrase: String, tags: [String] = [], reminderTitle: String = "") -> GeneratedIdea {
        GeneratedIdea(title: " A title ", summary: "Summary", category: .product, tags: tags, nextSteps: ["", "Do it"],
                      openQuestions: [], reminderTitle: reminderTitle, reminderTimePhrase: phrase)
    }

    @Test func cleansModelOutput() {
        let draft = generated(phrase: "", tags: ["#App", "app", " ", "Home"]).draft()
        #expect(draft.title == "A title")
        #expect(draft.tags == ["app", "home"])
        #expect(draft.nextSteps == ["Do it"])
        #expect(draft.reminder == nil)
    }

    @Test func turnsATimePhraseIntoAFutureDate() throws {
        let reminder = try #require(generated(phrase: "tomorrow at 9am").draft().reminder)
        #expect(Calendar.current.isDateInTomorrow(reminder.date))
        #expect(Calendar.current.component(.hour, from: reminder.date) == 9)
        #expect(reminder.title == "A title")
    }

    @Test(arguments: ["someday", "January 3, 2001", "none"])
    func ignoresVagueAndPastTimes(phrase: String) {
        #expect(generated(phrase: phrase).draft().reminder == nil)
    }

    @Test func provisionalTitleUsesTheFirstLineAndCutsAtAWord() {
        #expect(Idea.provisionalTitle(for: "Short one\nmore detail") == "Short one")
        #expect(Idea.provisionalTitle(for: "alpha beta gamma", limit: 12) == "alpha beta…")
        #expect(Idea.provisionalTitle(for: String(repeating: "字", count: 20), limit: 5) == "字字字字字…")
    }
}

struct AppearanceTests {
    private func luminance(_ color: UIColor) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: nil)
        let parts = [r, g, b].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }

    /// 4.5 to 1 is the accessibility minimum for normal text.
    @Test(arguments: AppColor.allCases, [UIUserInterfaceStyle.light, .dark])
    func everyColorStandsOutFromTheBackground(color: AppColor, style: UIUserInterfaceStyle) {
        let traits = UITraitCollection(userInterfaceStyle: style)
        for background in [UIColor.systemBackground, .systemGroupedBackground, .secondarySystemGroupedBackground] {
            let values = [color.uiColor, background].map { luminance($0.resolvedColor(with: traits)) }.sorted()
            #expect((values[1] + 0.05) / (values[0] + 0.05) >= 4.5)
        }
    }
}

@MainActor
struct IdeaProcessorTests {
    private struct Fake: IdeaIntelligence {
        struct Failure: Error {}
        var availability: IntelligenceAvailability = .available
        var fails = false

        func structure(_ text: String) async throws -> IdeaDraft {
            if fails { throw Failure() }
            return IdeaDraft(title: "Organized", summary: text, category: .creative, tags: ["a"],
                             nextSteps: ["One", "Two"], openQuestions: [], reminder: nil)
        }

        func insight(for ideas: [IdeaDigest]) async throws -> IdeaInsight {
            if fails { throw Failure() }
            return IdeaInsight(headline: "Pattern", detail: "", themes: [], focusIdeaID: ideas.first?.id, focusReason: "")
        }
    }

    private let container = try! ModelContainer(for: Idea.self, configurations: .init(isStoredInMemoryOnly: true))

    private func processor(_ fake: Fake) -> IdeaProcessor {
        IdeaProcessor(intelligence: fake, defaults: UserDefaults(suiteName: UUID().uuidString)!)
    }

    private func insert(_ text: String) -> Idea {
        let idea = Idea(text: text, source: .text)
        container.mainContext.insert(idea)
        return idea
    }

    @Test func organizesAnIdeaAndKeepsTheOriginal() async {
        let idea = insert("raw words")
        await processor(Fake()).process(idea)
        #expect(idea.status == .structured)
        #expect(idea.title == "Organized")
        #expect(idea.originalText == "raw words")
        #expect(idea.orderedSteps.map(\.text) == ["One", "Two"])
    }

    @Test func organizingAgainReplacesStepsInsteadOfAddingThem() async throws {
        let idea = insert("raw")
        let p = processor(Fake())
        await p.process(idea)
        await p.process(idea)
        #expect(idea.steps.count == 2)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<IdeaStep>()) == 2)
    }

    @Test func aFailureKeepsTheIdea() async {
        let idea = insert("raw words")
        await processor(Fake(fails: true)).process(idea)
        #expect(idea.status == .failed)
        #expect(idea.originalText == "raw words")
    }

    @Test func ideasWaitWhileUnavailableAndAreOrganizedLater() async {
        let idea = insert("raw")
        await processor(Fake(availability: .notEnabled)).processPending(in: container.mainContext)
        #expect(idea.status == .pending)
        await processor(Fake()).processPending(in: container.mainContext)
        #expect(idea.status == .structured)
    }

    @Test func insightNeedsThreeOrganizedIdeas() async {
        let p = processor(Fake())
        let ideas = [insert("1"), insert("2"), insert("3")]
        for idea in ideas.prefix(2) { await p.process(idea) }
        await p.refreshInsight(for: ideas)
        #expect(p.insight == nil)
        await p.process(ideas[2])
        await p.refreshInsight(for: ideas)
        #expect(p.insight?.headline == "Pattern")
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ReminderTests {
    /// Stands in for the system, so tests never touch real notifications.
    private actor Fake: ReminderNotifications {
        var scheduled: [String: ReminderNotice] = [:]
        let allows: Bool
        init(allows: Bool = true) { self.allows = allows }

        func isDenied() -> Bool { !allows }
        func requestPermission() -> Bool { allows }
        func add(_ notice: ReminderNotice) { scheduled[notice.id] = notice }
        func cancel(_ ids: [String]) { ids.forEach { scheduled[$0] = nil } }
    }

    private let container = try! ModelContainer(for: Idea.self, configurations: .init(isStoredInMemoryOnly: true))

    private func insertIdea() -> Idea {
        let idea = Idea(text: "raw", source: .text)
        container.mainContext.insert(idea)
        return idea
    }

    @Test func addingCompletingAndReopeningKeepTheNotificationInStep() async throws {
        let fake = Fake()
        let scheduler = ReminderScheduler(notifications: fake)
        let idea = insertIdea()
        await scheduler.add(title: "Call", date: .now.addingTimeInterval(3_600), to: idea)
        let reminder = try #require(idea.reminders.first)
        let id = reminder.id.uuidString
        #expect(await fake.scheduled[id]?.title == "Call")
        #expect(await fake.scheduled[id]?.ideaID == idea.id.uuidString)

        await scheduler.setDone(true, for: reminder)
        #expect(await fake.scheduled.isEmpty)
        await scheduler.setDone(false, for: reminder)
        #expect(await fake.scheduled.count == 1)
    }

    @Test func aReminderIsKeptWhenNotificationsAreOff() async {
        let fake = Fake(allows: false)
        let scheduler = ReminderScheduler(notifications: fake)
        let idea = insertIdea()
        await scheduler.add(title: "Call", date: .now.addingTimeInterval(3_600), to: idea)
        #expect(idea.reminders.count == 1)
        #expect(scheduler.notificationsDenied)
        #expect(await fake.scheduled.isEmpty)
    }

    @Test func deletingAnIdeaDeletesItsRemindersAndNotifications() async throws {
        let fake = Fake()
        let scheduler = ReminderScheduler(notifications: fake)
        let idea = insertIdea()
        await scheduler.add(title: "Call", date: .now.addingTimeInterval(3_600), to: idea)
        scheduler.delete(idea)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<IdeaReminder>()) == 0)
        #expect(idea.isRemoved)
        while await !fake.scheduled.isEmpty { await Task.yield() } // Bounded by the time limit.
    }
}

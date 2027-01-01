import Foundation

/// The dashboard's numbers, worked out from plain values so they can be tested.
struct IdeaStats: Equatable {
    struct Entry {
        var createdAt: Date
        var category: IdeaCategory
        var openSteps: Int
    }

    struct Day: Identifiable, Equatable {
        var date: Date
        var count: Int
        var id: Date { date }
    }

    struct CategoryCount: Identifiable, Equatable {
        var category: IdeaCategory
        var count: Int
        var id: IdeaCategory { category }
    }

    var lastSevenDays: Int
    var previousSevenDays: Int
    /// Days in a row with an idea. Today doesn't break the streak until it's over.
    var streak: Int
    var openSteps: Int
    var days: [Day]
    var categories: [CategoryCount]

    init(entries: [Entry], now: Date = .now, calendar: Calendar = .current, dayCount: Int = 14) {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: today) ?? today
        }
        let perDay = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.createdAt) }
            .mapValues(\.count)
        func total(_ offsets: ClosedRange<Int>) -> Int {
            offsets.reduce(0) { $0 + perDay[day($1), default: 0] }
        }

        lastSevenDays = total(-6...0)
        previousSevenDays = total(-13 ... -7)
        openSteps = entries.reduce(0) { $0 + $1.openSteps }
        days = (0..<dayCount).reversed().map { Day(date: day(-$0), count: perDay[day(-$0), default: 0]) }

        var offset = perDay[today] == nil ? -1 : 0
        var run = 0
        while perDay[day(offset)] != nil {
            run += 1
            offset -= 1
        }
        streak = run

        let perCategory = Dictionary(grouping: entries, by: \.category).mapValues(\.count)
        categories = IdeaCategory.allCases
            .compactMap { c in perCategory[c].map { CategoryCount(category: c, count: $0) } }
            .sorted { $0.count > $1.count }
    }
}

extension IdeaStats {
    init(ideas: [Idea]) {
        self.init(entries: ideas.map {
            Entry(createdAt: $0.createdAt, category: $0.category,
                  openSteps: $0.steps.filter { !$0.isDone }.count)
        })
    }
}

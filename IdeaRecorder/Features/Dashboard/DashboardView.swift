import Charts
import SwiftData
import SwiftUI

struct DashboardView: View {
    @Query(sort: \Idea.createdAt, order: .reverse) private var ideas: [Idea]
    @Query(filter: #Predicate<IdeaReminder> { !$0.isDone }, sort: \.dueDate) private var upcoming: [IdeaReminder]
    @Environment(AppRouter.self) private var router
    @Environment(IdeaProcessor.self) private var processor
    @State private var showsSettings = false

    private var insightTrigger: [String] { ideas.filter { $0.status == .structured }.map { $0.title + $0.summary } }

    var body: some View {
        NavigationStack {
            Group {
                if ideas.isEmpty {
                    ContentUnavailableView {
                        Label("No Ideas Yet", systemImage: "lightbulb")
                    } description: {
                        Text("Type or say your first idea. It’s organized for you, and patterns across your ideas show up here.")
                    } actions: {
                        Button("Record an Idea") { router.capture = .voice }
                            .prominentAction()
                    }
                } else {
                    content(IdeaStats(ideas: ideas))
                }
            }
            .navigationTitle("Dashboard")
            .toolbar {
                Button("Settings", systemImage: "gearshape") { showsSettings = true }
            }
            .sheet(isPresented: $showsSettings) { SettingsView() }
            .navigationDestination(for: Idea.self) { IdeaDetailView(idea: $0) }
        }
        .task(id: insightTrigger) { await processor.refreshInsight(for: ideas) }
    }

    private func content(_ stats: IdeaStats) -> some View {
        List {
            IntelligenceNotice()
            Section("Last 7 Days") { StatsRow(stats: stats) }
            InsightSection(ideas: ideas)
            if !upcoming.isEmpty {
                Section("Up Next") {
                    ForEach(upcoming.prefix(3)) { ReminderRow(reminder: $0) }
                    if upcoming.count > 3 {
                        Button("Show All Reminders") { router.tab = .reminders }.listAction()
                    }
                }
            }
            Section("Ideas per Day") { ActivityChart(days: stats.days) }
            Section("By Category") { CategoryChart(categories: stats.categories) }
        }
    }
}

private struct StatsRow: View {
    let stats: IdeaStats
    @Environment(\.dynamicTypeSize) private var typeSize

    private var change: LocalizedStringKey {
        let difference = stats.lastSevenDays - stats.previousSevenDays
        if difference == 0 { return "Same as before" }
        return difference > 0 ? "\(difference) more than before" : "\(-difference) fewer than before"
    }

    var body: some View {
        // Side by side normally, stacked when text is very large.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            stat(stats.lastSevenDays, "Ideas", note: change)
            stat(stats.streak, "Day Streak", note: stats.streak == 0 ? "Record one today" : "In a row")
            stat(stats.openSteps, "Open Steps", note: "All ideas")
        }
        .padding(.vertical, 4)
    }

    private func stat(_ value: Int, _ title: LocalizedStringKey, note: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value, format: .number).font(.title.bold())
            Text(title).font(.subheadline)
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct InsightSection: View {
    let ideas: [Idea]
    @Environment(IdeaProcessor.self) private var processor

    var body: some View {
        Section {
            if let insight = processor.insight {
                VStack(alignment: .leading, spacing: 8) {
                    Text(insight.headline).font(.headline)
                    Text(insight.detail)
                    if !insight.themes.isEmpty {
                        Text(insight.themes, format: .list(type: .and))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Themes: \(insight.themes.formatted())")
                    }
                }
                .padding(.vertical, 4)
                if let focus = ideas.first(where: { $0.id == insight.focusIdeaID }) {
                    NavigationLink(value: focus) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Work on Next").font(.caption).foregroundStyle(.secondary)
                            Text(focus.title).font(.headline)
                            Text(insight.focusReason).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            } else if processor.isGeneratingInsight {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Looking for patterns…").foregroundStyle(.secondary)
                }
            } else {
                Text(placeholder).foregroundStyle(.secondary)
            }
            if processor.availability == .available, processor.insight != nil || processor.insightFailed {
                Button("Refresh Insight", systemImage: "arrow.clockwise") {
                    Task { await processor.refreshInsight(for: ideas, force: true) }
                }
                .listAction()
                .disabled(processor.isGeneratingInsight)
            }
        } header: {
            Label("Insight", systemImage: "eye")
        } footer: {
            if processor.insight != nil {
                Text("Written by Apple Intelligence from your recent ideas. It can make mistakes.")
            }
        }
    }

    private var placeholder: LocalizedStringKey {
        if processor.insightFailed { return "An insight couldn’t be written. Try again." }
        if processor.availability != .available { return "Insights appear when Apple Intelligence is available." }
        return "Insights appear after \(IdeaProcessor.minimumIdeasForInsight) organized ideas."
    }
}

private struct ActivityChart: View {
    let days: [IdeaStats.Day]
    @State private var selectedDate: Date?

    private var selected: IdeaStats.Day? {
        selectedDate.flatMap { date in days.first { Calendar.current.isDate($0.date, inSameDayAs: date) } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let selected {
                    Text("\(selected.date, format: .dateTime.weekday().month().day()): ^[\(selected.count) idea](inflect: true)")
                } else {
                    Text("Last \(days.count) days")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Chart(days) { day in
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Ideas", day.count), width: .ratio(0.6))
                    .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                    .foregroundStyle(.tint)
                    .opacity(selected == nil || selected == day ? 1 : 0.4)
            }
            .chartXSelection(value: $selectedDate)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 4)) {
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartYScale(domain: 0...max(4, days.map(\.count).max() ?? 0))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 160)
        }
        .padding(.vertical, 4)
    }
}

/// Bars with their name and count above them, so labels have room at any text size.
private struct CategoryChart: View {
    let categories: [IdeaStats.CategoryCount]
    @ScaledMetric private var barHeight = 8

    private var largest: Int { max(1, categories.map(\.count).max() ?? 1) }

    var body: some View {
        VStack(spacing: 14) {
            ForEach(categories) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(String(localized: item.category.title), systemImage: item.category.symbol)
                        Spacer()
                        Text(item.count, format: .number).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.subheadline)
                    GeometryReader { space in
                        Capsule()
                            .fill(.tint)
                            .frame(width: space.size.width * CGFloat(item.count) / CGFloat(largest))
                    }
                    .frame(height: barHeight)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Says why ideas aren't being organized, and what the person can do.
struct IntelligenceNotice: View {
    @Environment(IdeaProcessor.self) private var processor

    var body: some View {
        if let message {
            Section {
                Label {
                    Text(message)
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.subheadline)
            }
        }
    }

    private var message: LocalizedStringKey? {
        switch processor.availability {
        case .available: nil
        case .notEnabled: "Turn on Apple Intelligence in Settings to organize your ideas. They’re saved in the meantime."
        case .preparing: "Apple Intelligence is still getting ready. Your ideas are saved and will be organized soon."
        case .unsupported: "This iPhone doesn’t support Apple Intelligence. You can still record ideas, organize them yourself, and set reminders."
        }
    }
}

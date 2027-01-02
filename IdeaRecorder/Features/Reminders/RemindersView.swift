import SwiftData
import SwiftUI

struct RemindersView: View {
    @Query(sort: \IdeaReminder.dueDate) private var all: [IdeaReminder]
    @Environment(ReminderScheduler.self) private var scheduler
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            // Moves reminders to Overdue as their time passes.
            TimelineView(.everyMinute) { timeline in
                let open = all.filter { !$0.isDone }
                List {
                    if scheduler.notificationsDenied, !open.isEmpty {
                        Section {
                            Text("Notifications are off, so reminders only show here.").font(.subheadline)
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                            }
                            .listAction()
                        }
                    }
                    section("Overdue", open.filter { $0.dueDate <= timeline.date })
                    section("Upcoming", open.filter { $0.dueDate > timeline.date })
                    section("Completed", all.filter(\.isDone).reversed())
                }
            }
            .overlay {
                if all.isEmpty {
                    ContentUnavailableView("No Reminders", systemImage: "bell",
                                           description: Text("Open an idea to set a reminder for it."))
                }
            }
            .navigationTitle("Reminders")
            .navigationDestination(for: Idea.self) { IdeaDetailView(idea: $0) }
        }
    }

    @ViewBuilder private func section(_ title: LocalizedStringKey, _ items: [IdeaReminder]) -> some View {
        if !items.isEmpty {
            Section(title) { ForEach(items) { ReminderRow(reminder: $0) } }
        }
    }
}

struct ReminderRow: View {
    let reminder: IdeaReminder
    var showsIdea = true
    @Environment(ReminderScheduler.self) private var scheduler
    @State private var isEditing = false

    private var isOverdue: Bool { !reminder.isDone && reminder.dueDate <= .now }

    var body: some View {
        if !reminder.isDeleted, reminder.modelContext != nil {
            Group {
                if showsIdea, let idea = reminder.idea {
                    NavigationLink(value: idea) { row }
                } else {
                    row
                }
            }
            .swipeActions {
                Button("Delete", systemImage: "trash", role: .destructive) { scheduler.delete(reminder) }
                Button("Edit", systemImage: "pencil") { isEditing = true }
            }
            .sheet(isPresented: $isEditing) {
                if let idea = reminder.idea { ReminderEditor(idea: idea, reminder: reminder) }
            }
        }
    }

    private var row: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Toggle("Complete \(reminder.title)", isOn: Binding(
                get: { reminder.isDone },
                set: { isDone in Task { await scheduler.setDone(isDone, for: reminder) } }
            ))
            .toggleStyle(ChecklistToggleStyle(showsLabel: false))
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.title).strikethrough(reminder.isDone)
                HStack(spacing: 4) {
                    if isOverdue { Image(systemName: "exclamationmark.circle").accessibilityLabel("Overdue") }
                    Text(reminder.dueDate, format: .dateTime.weekday().month().day().hour().minute())
                }
                .font(.subheadline)
                .fontWeight(isOverdue ? .semibold : .regular)
                .foregroundStyle(isOverdue ? .primary : .secondary)
            }
        }
    }
}

struct ReminderEditor: View {
    let idea: Idea
    var reminder: IdeaReminder?
    @Environment(\.dismiss) private var dismiss
    @Environment(ReminderScheduler.self) private var scheduler
    @State private var title: String
    @State private var date: Date

    init(idea: Idea, reminder: IdeaReminder? = nil) {
        self.idea = idea
        self.reminder = reminder
        _title = State(initialValue: reminder?.title ?? idea.title)
        _date = State(initialValue: reminder.map(\.dueDate).flatMap { $0 > .now ? $0 : nil } ?? Self.nextHour)
    }

    private static var nextHour: Date {
        Calendar.current.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime)
            ?? .now.addingTimeInterval(3_600)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title, axis: .vertical)
                DatePicker("When", selection: $date, in: Date.now...)
            }
            .navigationTitle(reminder == nil ? "New Reminder" : "Edit Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", role: .confirm) { save() }
                        .disabled(title.trimmed.isEmpty)
                        .accessibilityIdentifier("saveReminder")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let title = title.trimmed
        Task {
            if let reminder {
                await scheduler.update(reminder, title: title, date: date)
            } else {
                await scheduler.add(title: title, date: date, to: idea)
            }
        }
        dismiss()
    }
}

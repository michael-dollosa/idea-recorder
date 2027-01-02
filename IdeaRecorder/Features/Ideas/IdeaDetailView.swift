import SwiftData
import SwiftUI

struct IdeaDetailView: View {
    let idea: Idea

    var body: some View {
        // A deleted idea can still be on screen for a moment, or open in another tab.
        if idea.isRemoved {
            ContentUnavailableView("Idea Deleted", systemImage: "trash")
        } else {
            IdeaDetailContent(idea: idea)
        }
    }
}

private struct IdeaDetailContent: View {
    @Bindable var idea: Idea

    @Environment(\.dismiss) private var dismiss
    @Environment(IdeaProcessor.self) private var processor
    @Environment(ReminderScheduler.self) private var reminders
    @State private var editsIdea = false
    @State private var addsReminder = false
    @State private var confirmsDelete = false
    @State private var confirmsOrganize = false
    @State private var newStep = ""

    private var isProcessing: Bool { processor.isProcessing(idea) }

    var body: some View {
        List {
            overview
            if !isProcessing { suggestedReminder }
            steps
            if !idea.openQuestions.isEmpty {
                Section("Open Questions") {
                    ForEach(idea.openQuestions, id: \.self) { Text($0) }
                }
            }
            reminderSection
            Section("Original") {
                Text(idea.originalText).textSelection(.enabled)
            }
        }
        .navigationTitle("Idea")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Edit") { editsIdea = true }
                    .disabled(isProcessing)
                Menu("More", systemImage: "ellipsis") {
                    ShareLink(item: idea.shareText)
                    Button(idea.isPinned ? "Unpin" : "Pin", systemImage: idea.isPinned ? "pin.slash" : "pin") {
                        idea.isPinned.toggle()
                    }
                    if processor.availability == .available {
                        Button("Organize Again", systemImage: "list.bullet.indent") { confirmsOrganize = true }
                            .disabled(isProcessing)
                    }
                    Divider()
                    Button("Delete Idea", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                        .tint(.red) // Menus draw icons in the main color, even for deleting.
                }
            }
        }
        .sheet(isPresented: $editsIdea) { IdeaEditor(idea: idea) }
        .sheet(isPresented: $addsReminder) { ReminderEditor(idea: idea) }
        .confirmationDialog("Delete this idea and its reminders?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete Idea", role: .destructive) {
                dismiss()
                reminders.delete(idea)
            }
        }
        .confirmationDialog("Organize this idea again?", isPresented: $confirmsOrganize, titleVisibility: .visible) {
            Button("Organize Again") { Task { await processor.process(idea) } }
        } message: {
            Text("This replaces the title, summary, steps, and questions. Your original words and reminders stay.")
        }
    }

    private var overview: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(idea.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if !idea.summary.isEmpty { Text(idea.summary) }
                if !idea.tags.isEmpty {
                    Text(idea.tags.map { "#" + $0 }.joined(separator: "  "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Tags: \(idea.tags.formatted())")
                }
            }
            .padding(.vertical, 4)
            if isProcessing {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Organizing your idea…").foregroundStyle(.secondary)
                }
            } else if idea.status == .failed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apple Intelligence couldn’t organize this idea. Your words are saved below.")
                        .foregroundStyle(.secondary)
                    Button("Try Again") { Task { await processor.process(idea) } }.listAction()
                }
            }
            LabeledContent("Category", value: String(localized: idea.category.title))
            LabeledContent("Recorded") {
                Text(idea.createdAt, format: .dateTime.month().day().hour().minute())
            }
        } footer: {
            if idea.status == .structured {
                Text("Organized by Apple Intelligence. Check anything important.")
            } else if idea.status == .pending, processor.availability != .available {
                Text("This idea will be organized when Apple Intelligence is available.")
            }
        }
    }

    @ViewBuilder private var suggestedReminder: some View {
        if let date = idea.suggestedReminderDate, date > .now {
            Section("Suggested Reminder") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(idea.suggestedReminderTitle ?? idea.title)
                    Text(date, format: .dateTime.weekday().month().day().hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Button("Add Reminder") {
                    let title = idea.suggestedReminderTitle ?? idea.title
                    clearSuggestion()
                    Task { await reminders.add(title: title, date: date, to: idea) }
                }
                .listAction()
                Button("Dismiss", role: .cancel, action: clearSuggestion)
            }
        }
    }

    private var steps: some View {
        Section("Next Steps") {
            ForEach(idea.orderedSteps) { step in
                Toggle(isOn: Bindable(step).isDone) {
                    Text(step.text)
                        .strikethrough(step.isDone)
                        .foregroundStyle(step.isDone ? .secondary : .primary)
                }
                .toggleStyle(.checklist)
            }
            .onDelete { offsets in
                let ordered = idea.orderedSteps
                offsets.forEach { idea.modelContext?.delete(ordered[$0]) }
            }
            TextField("Add a Step", text: $newStep)
                .onSubmit(addStep)
                .submitLabel(.done)
                .disabled(isProcessing)
        }
    }

    private var reminderSection: some View {
        Section("Reminders") {
            ForEach(idea.reminders.sorted { $0.dueDate < $1.dueDate }) { ReminderRow(reminder: $0, showsIdea: false) }
            Button("New Reminder", systemImage: "plus") { addsReminder = true }.listAction()
        }
    }

    private func clearSuggestion() {
        idea.suggestedReminderDate = nil
        idea.suggestedReminderTitle = nil
    }

    private func addStep() {
        let text = newStep.trimmed
        guard !text.isEmpty else { return }
        idea.steps.append(IdeaStep(text: text, order: (idea.steps.map(\.order).max() ?? -1) + 1))
        newStep = ""
    }
}

private struct IdeaEditor: View {
    let idea: Idea
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var summary: String
    @State private var category: IdeaCategory
    @State private var tags: String

    init(idea: Idea) {
        self.idea = idea
        _title = State(initialValue: idea.title)
        _summary = State(initialValue: idea.summary)
        _category = State(initialValue: idea.category)
        _tags = State(initialValue: idea.tags.joined(separator: ", "))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Title") { TextField("Title", text: $title, axis: .vertical) }
                Section("Summary") { TextField("Summary", text: $summary, axis: .vertical) }
                Section {
                    Picker("Category", selection: $category) {
                        ForEach(IdeaCategory.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    TextField("Tags", text: $tags).textInputAutocapitalization(.never)
                } header: {
                    Text("Tags")
                } footer: {
                    Text("Separate tags with commas.")
                }
            }
            .navigationTitle("Edit Idea")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ToolbarSaveButton {
                        idea.title = title.trimmed
                        idea.summary = summary.trimmed
                        idea.category = category
                        idea.tags = tags.split(separator: ",").map { String($0).replacing("#", with: "") }.cleaned(limit: 10)
                        dismiss()
                    }
                    .disabled(title.trimmed.isEmpty)
                }
            }
        }
    }
}

/// A round checkbox, as in Apple's Reminders. VoiceOver still reads a toggle.
struct ChecklistToggleStyle: ToggleStyle {
    /// False shows only the circle, for rows where the text does something else.
    var showsLabel = true

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(configuration.isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .imageScale(.large)
                if showsLabel {
                    configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

extension ToggleStyle where Self == ChecklistToggleStyle {
    static var checklist: ChecklistToggleStyle { ChecklistToggleStyle() }
}

extension Idea {
    var shareText: String {
        var parts = [title]
        parts.append(summary.isEmpty ? originalText : summary)
        if !steps.isEmpty {
            parts.append(orderedSteps.map { ($0.isDone ? "✓ " : "• ") + $0.text }.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n\n")
    }
}

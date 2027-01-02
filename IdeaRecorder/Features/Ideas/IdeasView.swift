import SwiftData
import SwiftUI

struct IdeasView: View {
    @Query(sort: \Idea.createdAt, order: .reverse) private var ideas: [Idea]
    @Environment(AppRouter.self) private var router
    @Environment(ReminderScheduler.self) private var reminders
    @State private var search = ""
    @State private var category: IdeaCategory?
    @State private var ideaToDelete: Idea?

    private var matches: [Idea] {
        let query = search.trimmed
        return ideas.filter { idea in
            (category == nil || idea.category == category)
                && (query.isEmpty || [idea.title, idea.summary, idea.originalText, idea.tags.joined(separator: " ")]
                    .contains { $0.localizedStandardContains(query) })
        }
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.ideasPath) {
            List {
                let pinned = matches.filter(\.isPinned)
                let others = matches.filter { !$0.isPinned }
                if !pinned.isEmpty {
                    Section("Pinned") { rows(pinned) }
                }
                if !others.isEmpty {
                    Section(pinned.isEmpty ? "" : "Ideas") { rows(others) }
                }
            }
            .overlay { emptyState }
            .navigationTitle("Ideas")
            .navigationDestination(for: Idea.self) { IdeaDetailView(idea: $0) }
            .searchable(text: $search, prompt: "Search Ideas")
            .toolbar {
                Menu("Filter", systemImage: "line.3.horizontal.decrease") {
                    Picker("Category", selection: $category) {
                        Text("All Ideas").tag(IdeaCategory?.none)
                        ForEach(IdeaCategory.allCases) { item in
                            Label(String(localized: item.title), systemImage: item.symbol).tag(Optional(item))
                        }
                    }
                }
                .symbolVariant(category == nil ? .none : .fill)
                .accessibilityValue(category.map { String(localized: $0.title) } ?? String(localized: "All Ideas"))
            }
            .confirmationDialog(
                "Delete this idea and its reminders?",
                isPresented: Binding(get: { ideaToDelete != nil }, set: { if !$0 { ideaToDelete = nil } }),
                titleVisibility: .visible,
                presenting: ideaToDelete
            ) { idea in
                Button("Delete Idea", role: .destructive) { reminders.delete(idea) }
            }
        }
    }

    private func rows(_ ideas: [Idea]) -> some View {
        ForEach(ideas) { idea in
            NavigationLink(value: idea) { IdeaRow(idea: idea) }
                .swipeActions(edge: .leading) {
                    Button(idea.isPinned ? "Unpin" : "Pin", systemImage: idea.isPinned ? "pin.slash" : "pin") {
                        idea.isPinned.toggle()
                    }
                    .tint(.gray)
                }
                .swipeActions(edge: .trailing) {
                    Button("Delete", systemImage: "trash") { ideaToDelete = idea }
                        .tint(.red)
                }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if ideas.isEmpty {
            ContentUnavailableView("No Ideas Yet", systemImage: "lightbulb",
                                   description: Text("Tap New Idea to type one, or the microphone to say it."))
        } else if matches.isEmpty {
            if search.trimmed.isEmpty {
                ContentUnavailableView("No Ideas in This Category", systemImage: "line.3.horizontal.decrease")
            } else {
                ContentUnavailableView.search(text: search)
            }
        }
    }
}

private struct IdeaRow: View {
    let idea: Idea
    @Environment(IdeaProcessor.self) private var processor

    var body: some View {
        if !idea.isRemoved {
            VStack(alignment: .leading, spacing: 4) {
                Text(idea.title).font(.headline).lineLimit(2)
                if !idea.summary.isEmpty {
                    Text(idea.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 12) {
                    if processor.isProcessing(idea) {
                        Label("Organizing…", systemImage: "list.bullet.indent")
                    } else {
                        Label(String(localized: idea.category.title), systemImage: idea.category.symbol)
                    }
                    Text(idea.createdAt, format: .relative(presentation: .named))
                    if idea.source == .voice {
                        Image(systemName: "mic").accessibilityLabel("Recorded by voice")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

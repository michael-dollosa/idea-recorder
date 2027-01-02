import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(IdeaProcessor.self) private var processor
    @Environment(ReminderScheduler.self) private var reminders
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            // Icons only. The names are still there for VoiceOver.
            Tab(value: AppTab.dashboard) {
                DashboardView()
            } label: {
                Image(.tabDashboard).accessibilityLabel("Dashboard")
            }
            .accessibilityLabel("Dashboard")
            Tab(value: AppTab.ideas) {
                IdeasView()
            } label: {
                Image(.tabIdeas).accessibilityLabel("Ideas")
            }
            .accessibilityLabel("Ideas")
            Tab(value: AppTab.reminders) {
                RemindersView()
            } label: {
                Image(.tabReminders).accessibilityLabel("Reminders")
            }
            .accessibilityLabel("Reminders")
            Tab(value: AppTab.settings) {
                SettingsView()
            } label: {
                Image(.tabSettings).accessibilityLabel("Settings")
            }
            .accessibilityLabel("Settings")
        }
        .tabViewBottomAccessory { CaptureBar() }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(item: $router.capture) { CaptureView(mode: $0) }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active else { return }
            Task { await processor.processPending(in: context) }
            Task { await reminders.refreshStatus() }
        }
        .onChange(of: router.ideaToOpen, initial: true) { openRequestedIdea() }
    }

    private func openRequestedIdea() {
        guard let id = router.ideaToOpen else { return }
        router.ideaToOpen = nil
        let match = FetchDescriptor<Idea>(predicate: #Predicate { $0.id == id })
        if let idea = try? context.fetch(match).first { router.show(idea) }
    }
}

/// Always within reach above the tab bar: tap to type, or tap the mic to talk.
private struct CaptureBar: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        HStack(spacing: 0) {
            Button {
                router.capture = .text
            } label: {
                Label("New Idea", systemImage: "square.and.pencil")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.leading)
                    .contentShape(.rect)
            }
            .accessibilityIdentifier("newIdea")
            .accessibilityShowsLargeContentViewer()

            Button {
                router.capture = .voice
            } label: {
                Image(systemName: "mic.fill")
                    .frame(minWidth: 44, maxHeight: .infinity)
                    .padding(.horizontal, 8)
                    .contentShape(.rect)
            }
            .foregroundStyle(.tint)
            .accessibilityLabel("Record Idea")
            .accessibilityShowsLargeContentViewer { Label("Record Idea", systemImage: "mic.fill") }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        // The bar has a fixed height, so text stops growing as it does in the tab bar.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

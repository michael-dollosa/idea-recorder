import SwiftData
import SwiftUI
import UserNotifications

@main
struct IdeaRecorderApp: App {
    private let container: ModelContainer
    private let notificationRouter: NotificationRouter
    @State private var processor: IdeaProcessor
    @State private var reminders = ReminderScheduler()
    @State private var router = AppRouter.shared

    init() {
        let intelligence: any IdeaIntelligence
        let defaults: UserDefaults
        do {
            #if DEBUG
            if SampleData.isRequested {
                container = try ModelContainer(for: Idea.self, configurations: .init(isStoredInMemoryOnly: true))
                intelligence = SampleIntelligence()
                defaults = SampleData.defaults()
                SampleData.fill(container.mainContext)
            } else {
                container = try ModelContainer(for: Idea.self)
                intelligence = AppleIntelligence()
                defaults = .standard
            }
            #else
            container = try ModelContainer(for: Idea.self)
            intelligence = AppleIntelligence()
            defaults = .standard
            #endif
        } catch {
            // Continuing without the store would silently lose new ideas.
            fatalError("Could not open the idea store: \(error)")
        }
        _processor = State(initialValue: IdeaProcessor(intelligence: intelligence, defaults: defaults))
        notificationRouter = NotificationRouter(router: .shared)
        UNUserNotificationCenter.current().delegate = notificationRouter
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(processor)
                .environment(reminders)
                .environment(router)
                #if DEBUG
                .preferredColorScheme(SampleData.isDarkRequested ? .dark : nil)
                #endif
        }
        .modelContainer(container)
    }
}

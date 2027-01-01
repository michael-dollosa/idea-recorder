import Foundation
import Observation
import SwiftData
import UserNotifications

/// Keeps reminders in the store and their notifications in step.
@MainActor
@Observable
final class ReminderScheduler {
    private(set) var notificationsDenied = false

    private var center: UNUserNotificationCenter { .current() }

    func refreshStatus() async {
        notificationsDenied = await center.notificationSettings().authorizationStatus == .denied
    }

    /// Saves the reminder first, so it still shows in the app if notifications are off.
    func add(title: String, date: Date, to idea: Idea) async {
        let reminder = IdeaReminder(title: title, dueDate: date)
        idea.reminders.append(reminder)
        try? idea.modelContext?.save()
        await schedule(reminder)
    }

    func update(_ reminder: IdeaReminder, title: String, date: Date) async {
        reminder.title = title
        reminder.dueDate = date
        reminder.isDone = false
        try? reminder.modelContext?.save()
        await schedule(reminder)
    }

    func setDone(_ isDone: Bool, for reminder: IdeaReminder) async {
        reminder.isDone = isDone
        try? reminder.modelContext?.save()
        if isDone { cancel([reminder]) } else { await schedule(reminder) }
    }

    func delete(_ reminder: IdeaReminder) {
        cancel([reminder])
        let context = reminder.modelContext
        context?.delete(reminder)
        try? context?.save()
    }

    /// Deletes an idea along with its reminders and their notifications.
    func delete(_ idea: Idea) {
        cancel(idea.reminders)
        let context = idea.modelContext
        context?.delete(idea)
        try? context?.save()
    }

    private func cancel(_ reminders: [IdeaReminder]) {
        let ids = reminders.map(\.id.uuidString)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func schedule(_ reminder: IdeaReminder) async {
        cancel([reminder])
        guard reminder.dueDate > .now else { return }

        let id = reminder.id.uuidString
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        if let idea = reminder.idea {
            if idea.title != reminder.title { content.body = idea.title }
            content.userInfo = [NotificationRouter.ideaKey: idea.id.uuidString]
        }
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.dueDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)

        // Asked here, when the person sets a reminder, so the reason is clear.
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        notificationsDenied = !granted
        guard granted, !reminder.isDeleted, !reminder.isDone else { return }
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

/// Opens the matching idea when someone taps a reminder.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let ideaKey = "ideaID"
    private let router: AppRouter

    init(router: AppRouter) { self.router = router }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = (response.notification.request.content.userInfo[Self.ideaKey] as? String).flatMap(UUID.init)
        nonisolated(unsafe) let done = completionHandler
        let router = router
        // UIKit expects the completion handler on the main thread.
        DispatchQueue.main.async {
            if let id { router.ideaToOpen = id }
            done()
        }
    }
}

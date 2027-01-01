import Foundation
import Observation
import SwiftData
import UserNotifications

/// Keeps reminders in the store and their notifications in step.
@MainActor
@Observable
final class ReminderScheduler {
    private(set) var notificationsDenied = false

    @ObservationIgnored private let notifications: any ReminderNotifications

    init(notifications: any ReminderNotifications = SystemNotifications()) {
        self.notifications = notifications
    }

    func refreshStatus() async {
        notificationsDenied = await notifications.isDenied()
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
        await schedule(reminder)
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
        guard !ids.isEmpty else { return }
        Task { await notifications.cancel(ids) }
    }

    /// Makes the notification match the reminder: added, moved, or removed.
    private func schedule(_ reminder: IdeaReminder) async {
        let id = reminder.id.uuidString
        guard !reminder.isDone, reminder.dueDate > .now else {
            await notifications.cancel([id])
            return
        }
        // Asked here, when the person sets a reminder, so the reason is clear.
        let granted = await notifications.requestPermission()
        notificationsDenied = !granted
        // The person may have changed the reminder while the alert was up.
        guard granted, !reminder.isDeleted, reminder.modelContext != nil,
              !reminder.isDone, reminder.dueDate > .now else { return }
        let ideaTitle = reminder.idea?.title ?? ""
        await notifications.add(ReminderNotice(
            id: id,
            title: reminder.title,
            body: ideaTitle == reminder.title ? "" : ideaTitle,
            ideaID: reminder.idea?.id.uuidString,
            date: reminder.dueDate
        ))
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

import Foundation
import UserNotifications

/// The details of one reminder notification.
struct ReminderNotice: Sendable, Equatable {
    var id: String
    var title: String
    var body: String
    var ideaID: String?
    var date: Date
}

protocol ReminderNotifications: Sendable {
    func isDenied() async -> Bool
    /// Asks for permission the first time; returns whether it's granted.
    func requestPermission() async -> Bool
    /// Adds a notification, replacing any with the same id.
    func add(_ notice: ReminderNotice) async
    func cancel(_ ids: [String]) async
}

/// An actor so that a slow notification service never holds up the main thread.
actor SystemNotifications: ReminderNotifications {
    private var center: UNUserNotificationCenter { .current() }

    func isDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func add(_ notice: ReminderNotice) async {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        if let ideaID = notice.ideaID { content.userInfo = [NotificationRouter.ideaKey: ideaID] }
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: notice.date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: notice.id, content: content, trigger: trigger))
    }

    func cancel(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

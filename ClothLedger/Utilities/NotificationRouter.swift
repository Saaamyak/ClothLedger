import Foundation
import UserNotifications

/// Shows reminders while the app is open and routes taps to the right batch.
final class NotificationRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    @Published var openBatchID: UUID?

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let raw = response.notification.request.content.userInfo["batchID"] as? String,
           let id = UUID(uuidString: raw) {
            DispatchQueue.main.async { self.openBatchID = id }
        }
        completionHandler()
    }
}

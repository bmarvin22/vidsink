import Foundation
import AppKit
import UserNotifications
import os

/// Completion and failure banners with actions (F-92).
enum VidSinkNotifications {
    private static let log = Logger(subsystem: "dev.vidsink.app.ui", category: "notifications")

    static func requestAuthorization() async {
        do {
            _ = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            log.error("Notification permission failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func registerCategories() {
        let reveal = UNNotificationAction(identifier: "VIDSINK_REVEAL", title: "Show in Finder")
        let open = UNNotificationAction(identifier: "VIDSINK_OPEN", title: "Open")
        let category = UNNotificationCategory(
            identifier: "VIDSINK_DONE",
            actions: [reveal, open],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func downloadFinished(title: String, path: String?) {
        let content = UNMutableNotificationContent()
        content.title = "Download finished"
        content.body = title
        content.categoryIdentifier = "VIDSINK_DONE"
        if let path { content.userInfo = ["path": path] }
        deliver(content, identifier: "done-\(UUID().uuidString)")
    }

    static func downloadFailed(title: String, message: String) {
        let content = UNMutableNotificationContent()
        content.title = "Download failed"
        content.body = "\(title) — \(message)"
        deliver(content, identifier: "fail-\(UUID().uuidString)")
    }

    private static func deliver(_ content: UNMutableNotificationContent, identifier: String) {
        guard UserDefaults.standard.object(forKey: "vidsink.general.notifications") as? Bool ?? true else { return }
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                log.error("Delivery failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

/// Handles the banner's click-through.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard let path = response.notification.request.content.userInfo["path"] as? String else { return }
        await MainActor.run {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

import SwiftUI
import UserNotifications

@main
struct LibrusDiaryApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = DiaryNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

private final class DiaryNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = DiaryNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}

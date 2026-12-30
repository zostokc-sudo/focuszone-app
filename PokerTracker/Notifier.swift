import Foundation
import UserNotifications

/// Rappels de concentration et de qualité des tables, en notifications locales (fonctionnent écran verrouillé).
enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func schedule(items: [[String: Any]], sound: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for item in items {
            guard let id = item["id"] as? String,
                  let atMs = (item["at"] as? NSNumber)?.doubleValue else { continue }
            let delay = Date(timeIntervalSince1970: atMs / 1000).timeIntervalSinceNow
            if delay < 1 { continue }
            let content = UNMutableNotificationContent()
            content.title = item["title"] as? String ?? "Focus Zone"
            content.body = item["body"] as? String ?? ""
            content.sound = sound ? UNNotificationSound(named: UNNotificationSoundName("carillon.wav")) : nil
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}

import Foundation
import UserNotifications

/// Evening reminder (rescheduled every time your steps change) and a daily morning nudge.
@MainActor
final class ReminderManager {
    static let shared = ReminderManager()
    private let eveningID = "eveningReminder"
    private let morningID = "morningNudge"

    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    private func minutes(for key: String, fallback: Int) -> Int {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
    }

    /// If you already hit your goal today, the next reminder moves to tomorrow.
    func refresh(steps: Int, goal: Int) {
        let defaults = UserDefaults.standard
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [eveningID])
        guard defaults.bool(forKey: "reminderEnabled") else { return }

        let total = minutes(for: "reminderMinutes", fallback: 18 * 60)
        var time = DateComponents()
        time.hour = total / 60
        time.minute = total % 60

        let cal = Calendar.current
        guard var fire = cal.nextDate(after: .now, matching: time, matchingPolicy: .nextTime) else { return }
        let remaining = goal - steps
        if remaining <= 0, cal.isDateInToday(fire) {
            fire = cal.date(byAdding: .day, value: 1, to: fire) ?? fire
        }

        let content = UNMutableNotificationContent()
        content.title = "Time for a walk"
        if cal.isDateInToday(fire) {
            content.body = "You're at \(steps.formatted()) steps. \(remaining.formatted()) to reach your goal."
        } else {
            content.body = "Let's hit \(goal.formatted()) steps today."
        }
        content.sound = .default

        let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: eveningID, content: content, trigger: trigger))
    }

    /// Repeats every day, so it keeps working even if you don't open the app.
    func refreshMorning() {
        let defaults = UserDefaults.standard
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [morningID])
        guard defaults.bool(forKey: "nudgeEnabled") else { return }

        let total = minutes(for: "nudgeMinutes", fallback: 8 * 60)
        var time = DateComponents()
        time.hour = total / 60
        time.minute = total % 60

        let content = UNMutableNotificationContent()
        content.title = "Good morning"
        content.body = "A new day, a fresh step goal. Open Pacewell for today's tip."
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        center.add(UNNotificationRequest(identifier: morningID, content: content, trigger: trigger))
    }
}

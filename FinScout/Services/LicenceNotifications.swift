import FinScoutCore
import UserNotifications

/// Local reminders for dates the angler typed in. FinScout does not check a licence with any agency.
enum LicenceNotifications {
    private static func identifier(_ id: UUID) -> String { "licence-\(id.uuidString)" }

    /// Returns false if notifications are not allowed. The licence is still saved.
    static func schedule(_ l: LicenceReminder) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        cancel(l.id)
        let calendar = Calendar.current
        guard let expiry = calendar.date(from: DateComponents(year: l.expires.year, month: l.expires.month, day: l.expires.day, hour: 9)),
              let fire = calendar.date(byAdding: .day, value: -l.remindDaysBefore, to: expiry), fire > Date() else { return true }
        let content = UNMutableNotificationContent()
        content.title = "Licence reminder"
        content.body = "\(l.name) expires on \(expiry.formatted(date: .long, time: .omitted)), by the date you entered."
        content.sound = .default
        let when = calendar.dateComponents([.year, .month, .day, .hour], from: fire)
        try? await center.add(UNNotificationRequest(identifier: identifier(l.id), content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        return true
    }
    static func cancel(_ id: UUID) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(id)]) }
    static func cancelAll() async { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
}

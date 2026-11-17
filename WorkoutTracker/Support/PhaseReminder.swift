import Foundation
import UserNotifications

/// A local notification on the morning the current phase has run its weeks, the same moment the
/// Train tab starts suggesting the switch. There is only ever one pending, for the active program.
@MainActor
enum PhaseReminder {
    static let notificationID = "phase-switch"
    static let hour = 9

    /// 9 in the morning of the day the phase's last week ends, or the morning after when the phase
    /// started later in the day than that. Nil when there is no phase to switch from.
    static func fireDate(for program: Program, calendar: Calendar = .current) -> Date? {
        guard program.isActive, program.currentPhase != nil else { return nil }
        guard let end = calendar.date(byAdding: .day, value: program.currentPhaseLength * 7, to: program.phaseStartedAt),
              let morning = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: end) else { return nil }
        return morning >= end ? morning : calendar.date(byAdding: .day, value: 1, to: morning)
    }

    static func message(for program: Program) -> (title: String, body: String) {
        let title = String(localized: "Time to switch phase", bundle: .app, locale: .app)
        guard let phase = program.currentPhase else { return (title, "") }
        let weeks = program.currentPhaseLength
        if let next = program.nextStep?.phase {
            return (title, String(localized: "\(weeks) weeks of \(phase.displayName) are done. \(next.displayName) · \(next.scheme) is next.", bundle: .app, locale: .app))
        }
        return (title, String(localized: "\(weeks) weeks of \(phase.displayName) are done. Pick your next phase.", bundle: .app, locale: .app))
    }

    /// Replaces the pending reminder with one for `program`, or removes it when reminders are off.
    static func update(for program: Program?, enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        guard enabled, let program, let date = fireDate(for: program), date > .now else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let message = message(for: program)
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger))
    }

    /// Asks for permission to send notifications, which also covers the rest timer. True when granted.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// A value that changes whenever the reminder would, for `task(id:)`.
    static func key(for program: Program?, enabled: Bool) -> String {
        guard enabled, let program else { return "off" }
        return [
            program.uuid.uuidString,
            program.currentPhase?.uuid.uuidString ?? "",
            "\(program.phaseStartedAt.timeIntervalSince1970)",
            "\(program.currentPhaseLength)",
            program.nextStep?.phase?.uuid.uuidString ?? "",
            // Rescheduled in the new language when it changes.
            Localization.shared.language.rawValue,
        ].joined(separator: "|")
    }
}

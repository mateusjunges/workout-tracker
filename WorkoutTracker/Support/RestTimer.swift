import Foundation
import Observation
import UserNotifications

@Observable
final class RestTimer {
    private(set) var endDate: Date?
    private(set) var total: TimeInterval = 0
    /// Incremented every time a rest period runs out, used to trigger haptics.
    private(set) var completions = 0

    private var task: Task<Void, Never>?
    private static let notificationID = "rest-timer"

    var isRunning: Bool { endDate != nil }

    func start(seconds: Int) {
        total = TimeInterval(seconds)
        schedule(until: .now.addingTimeInterval(total))
    }

    func add(_ seconds: Int) {
        guard let endDate else { return }
        let newEnd = endDate.addingTimeInterval(TimeInterval(seconds))
        guard newEnd > .now else { return skip() }
        total = max(total + TimeInterval(seconds), 1)
        schedule(until: newEnd)
    }

    /// Asks up front so the system prompt does not interrupt logging a set.
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func skip() {
        task?.cancel()
        endDate = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    private func schedule(until date: Date) {
        endDate = date
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow))
            guard !Task.isCancelled, let self else { return }
            self.endDate = nil
            self.completions += 1
        }
        scheduleNotification(at: date)
    }

    private func scheduleNotification(at date: Date) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        let interval = date.timeIntervalSinceNow
        guard interval > 1 else { return }

        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = "Time for your next set."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }
}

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
    private let defaults: UserDefaults
    private let notifies: Bool
    private static let notificationID = "rest-timer"
    private static let endKey = "restEndDate"
    private static let totalKey = "restTotal"

    var isRunning: Bool { endDate != nil }

    /// Restores a rest still running from before the app was closed, for example when iOS ended
    /// it in the background. `notifies` is off in tests.
    init(defaults: UserDefaults = .standard, notifies: Bool = true) {
        self.defaults = defaults
        self.notifies = notifies
        if let end = defaults.object(forKey: Self.endKey) as? Date, end > .now {
            total = defaults.double(forKey: Self.totalKey)
            run(until: end)
        } else {
            clearSaved()
        }
    }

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
        clearSaved()
        if notifies {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        }
    }

    private func schedule(until date: Date) {
        run(until: date)
        defaults.set(date, forKey: Self.endKey)
        defaults.set(total, forKey: Self.totalKey)
        scheduleNotification(at: date)
    }

    /// Counts down to `date` without touching the notification, which is already pending when
    /// a saved rest is restored.
    private func run(until date: Date) {
        endDate = date
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow))
            guard !Task.isCancelled, let self else { return }
            self.endDate = nil
            self.clearSaved()
            self.completions += 1
        }
    }

    private func clearSaved() {
        defaults.removeObject(forKey: Self.endKey)
        defaults.removeObject(forKey: Self.totalKey)
    }

    private func scheduleNotification(at date: Date) {
        guard notifies else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        let interval = date.timeIntervalSinceNow
        guard interval > 1 else { return }

        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Rest is over", bundle: .app, locale: .app)
            content.body = String(localized: "Time for your next set.", bundle: .app, locale: .app)
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }
}

import Foundation
import SwiftData
import Testing
@testable import WorkoutTracker

@MainActor
struct SessionEffortTests {
    @Test func usesFostersAnchors() {
        let anchors = [0: "Rest", 1: "Very, very easy", 2: "Easy", 3: "Moderate", 4: "Somewhat hard", 5: "Hard", 7: "Very hard", 10: "Maximal"]
        for (effort, label) in anchors {
            #expect(SessionEffort.label(for: effort) == label)
        }
        #expect(SessionEffort.label(for: 6) == "Hard to very hard")
        #expect(SessionEffort.label(for: 9) == "Very hard to maximal")
    }

    @Test func loadIsEffortTimesWholeMinutes() {
        #expect(SessionEffort.load(effort: 7, duration: 62 * 60 + 20) == 434)
        #expect(SessionEffort.load(effort: 7, duration: 62 * 60 + 40) == 441)
        #expect(SessionEffort.load(effort: 0, duration: 3_600) == 0)
        // A workout finished straight away still counts as a minute.
        #expect(SessionEffort.load(effort: 5, duration: 10) == 5)
        #expect(SessionEffort.load(effort: 14, duration: 600) == 100)
    }

    @Test func aWorkoutWithoutARatingHasNoLoad() throws {
        let store = try TestStore()
        let workout = store.finishedWorkout(daysAgo: 0, [(store.exercise("Bench Press"), [(100, 5)])])

        #expect(workout.effort == nil)
        #expect(!workout.isRated)
        #expect(workout.sessionLoad == nil)
        #expect(workout.feelings.isEmpty)
        #expect(workout.note == nil)

        workout.rate(8)
        #expect(workout.sessionLoad == 480)
    }

    @Test func aRunningWorkoutHasNoLoadYet() throws {
        let store = try TestStore()
        let workout = store.activeWorkout([store.exercise("Bench Press")], sets: 3)

        workout.rate(6)

        #expect(workout.sessionLoad == nil)
    }

    @Test func ratingStampsTheTimeAndClearingRemovesIt() throws {
        let store = try TestStore()
        let workout = store.finishedWorkout(daysAgo: 0, [(store.exercise("Bench Press"), [(100, 5)])])

        workout.rate(12)
        #expect(workout.effort == 10)
        let stamp = try #require(workout.effortRatedAt)

        // The same rating again keeps the first time.
        workout.rate(10)
        #expect(workout.effortRatedAt == stamp)

        workout.rate(nil)
        #expect(workout.effort == nil)
        #expect(workout.effortRatedAt == nil)
    }

    @Test func keepsFeelingsInOrderAndThoseFromANewerVersion() throws {
        let store = try TestStore()
        let workout = store.finishedWorkout(daysAgo: 0, [(store.exercise("Bench Press"), [(100, 5)])])
        workout.feelingsRaw = "sore,focused"

        workout.feelings = [.poorSleep, .strong, .sore]

        #expect(workout.feelings == [.strong, .poorSleep, .sore])
        #expect(workout.feelingsRaw == "strong,poorSleep,sore,focused")

        workout.feelings = []
        #expect(workout.feelingsRaw == "focused")
    }

    @Test func anEmptyNoteIsNoNote() throws {
        let store = try TestStore()
        let workout = store.finishedWorkout(daysAgo: 0, [(store.exercise("Bench Press"), [(100, 5)])])

        workout.setNote("Shoulder felt off")
        #expect(workout.note == "Shoulder felt off")

        workout.setNote("  \n")
        #expect(workout.note == nil)
    }
}

@MainActor
struct TrainingLoadTests {
    /// Weeks start on Monday in UTC, so the expectations do not depend on the machine's settings.
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Wednesday 19 November 2025, noon.
    private var now: Date { date(19, hour: 12) }

    private func date(_ day: Int, month: Int = 11, hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: 2025, month: month, day: day, hour: hour))!
    }

    @discardableResult
    private func workout(_ store: TestStore, on start: Date, minutes: Double = 60, effort: Int?) -> Workout {
        let workout = Workout(name: "Workout", startedAt: start)
        store.context.insert(workout)
        workout.finishedAt = start.addingTimeInterval(minutes * 60)
        workout.rate(effort)
        return workout
    }

    @Test func addsUpTheRatedSessionsOfEachWeek() throws {
        let store = try TestStore()
        // This week: Monday rated, Tuesday not.
        workout(store, on: date(17), effort: 7)
        workout(store, on: date(18), minutes: 45, effort: nil)
        // Last week: two rated sessions.
        workout(store, on: date(10), effort: 6)
        workout(store, on: date(14), minutes: 30, effort: 8)
        // Four weeks ago, outside a three week window.
        workout(store, on: date(27, month: 10), effort: 9)
        // Still running.
        let running = Workout(name: "Running", startedAt: date(19, hour: 11))
        store.context.insert(running)
        running.rate(5)

        let load = TrainingLoad(try store.context.fetch(FetchDescriptor<Workout>()), weeks: 3, now: now, calendar: calendar)

        #expect(load.weeks.map(\.start) == [date(3, hour: 0), date(10, hour: 0), date(17, hour: 0)])
        #expect(load.weeks.map(\.load) == [0, 600, 420])
        #expect(load.weeks.map(\.sessions) == [0, 2, 2])
        #expect(load.weeks.map(\.ratedSessions) == [0, 2, 1])
        #expect(load.weeks.map(\.averageEffort) == [nil, 7, 7])
        #expect(load.current?.load == 420)
    }

    @Test func averagesTheFourWeeksBeforeThisOne() throws {
        let store = try TestStore()
        workout(store, on: date(17), effort: 10)
        // Last week 600, two weeks ago 300, three weeks ago nothing, four weeks ago only unrated.
        workout(store, on: date(10), effort: 10)
        workout(store, on: date(3), minutes: 30, effort: 10)
        workout(store, on: date(20, month: 10), effort: nil)
        // Five weeks ago, outside the average.
        workout(store, on: date(13, month: 10), effort: 10)

        let load = TrainingLoad(try store.context.fetch(FetchDescriptor<Workout>()), weeks: 8, now: now, calendar: calendar)

        // (600 + 300 + 0) / 3: the week with only an unrated workout says nothing about its load.
        #expect(load.recentAverage == 300)
    }

    @Test func hasNoAverageWithoutRatings() throws {
        let store = try TestStore()
        workout(store, on: date(10), effort: nil)
        workout(store, on: date(17), effort: 8)

        let load = TrainingLoad(try store.context.fetch(FetchDescriptor<Workout>()), weeks: 8, now: now, calendar: calendar)

        #expect(load.recentAverage == nil)
        #expect(load.current?.load == 480)
    }

    @Test func listsTheLastFourWeeksNewestFirst() throws {
        let store = try TestStore()
        workout(store, on: date(27, month: 10), effort: 9)
        workout(store, on: date(28, month: 10), effort: 4)
        workout(store, on: date(12), effort: 6)
        workout(store, on: date(18), effort: nil)

        let load = TrainingLoad(try store.context.fetch(FetchDescriptor<Workout>()), weeks: 8, now: now, calendar: calendar)

        #expect(load.recentSessions.map(\.startedAt) == [date(18), date(12), date(28, month: 10), date(27, month: 10)])
        #expect(abs((load.recentAverageEffort ?? 0) - 19.0 / 3) < 0.001)
    }
}

@MainActor
struct EffortBackupTests {
    @Test func backupsKeepTheRating() throws {
        let source = try TestStore()
        let workout = source.finishedWorkout(daysAgo: 1, [(source.exercise("Squat", .legs), [(100, 5)])])
        workout.rate(8)
        workout.feelings = [.strong, .sore]
        workout.setNote("New belt")
        let target = try TestStore()

        let data = try Backup.make(from: source.context).encoded()
        _ = try Backup.decode(data).restore(into: target.context)

        let restored = try #require(try target.context.fetch(FetchDescriptor<Workout>()).first)
        #expect(restored.effort == 8)
        #expect(restored.effortRatedAt != nil)
        #expect(restored.feelings == [.strong, .sore])
        #expect(restored.note == "New belt")
        #expect(restored.sessionLoad == 480)
    }

    @Test func aBackupFromBeforeRatingsRestoresUnrated() throws {
        let source = try TestStore()
        source.finishedWorkout(daysAgo: 1, [(source.exercise("Squat", .legs), [(100, 5)])])
        let data = try Backup.make(from: source.context).encoded()

        // The same backup as an earlier version wrote it, without the rating keys.
        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var workouts = try #require(json["workouts"] as? [[String: Any]])
        for key in ["effort", "effortRatedAt", "feelings", "note"] {
            #expect(workouts[0][key] == nil)
            workouts[0].removeValue(forKey: key)
        }
        json["workouts"] = workouts
        let old = try JSONSerialization.data(withJSONObject: json)
        let target = try TestStore()

        let summary = try Backup.decode(old).restore(into: target.context)

        #expect(summary.workouts == 1)
        let restored = try #require(try target.context.fetch(FetchDescriptor<Workout>()).first)
        #expect(restored.effort == nil)
        #expect(restored.feelingsRaw == "")
        #expect(restored.note == nil)
    }
}

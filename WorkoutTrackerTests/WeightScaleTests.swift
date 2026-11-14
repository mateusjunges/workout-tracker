import Foundation
import Testing
@testable import WorkoutTracker

@MainActor
struct WeightScaleTests {
    @Test func barbellStartsAtTheBarAndMovesByTheSmallestPlatePair() {
        let settings = makeSettings()
        let scale = settings.weightScale(for: .barbell)

        #expect(scale.minimum == 20)
        #expect(scale.start == 20)
        #expect(scale.step == 2.5)
        #expect(scale.value(at: 0) == 20)
        #expect(scale.value(at: 1) == 22.5)
        #expect(scale.value(at: 16) == 60)
    }

    @Test func barbellFollowsTheBarAndPlatesTheUserSet() {
        let settings = makeSettings()
        settings.barWeight = 15
        settings.plates = [20, 10, 5]

        let scale = settings.weightScale(for: .barbell)

        #expect(scale.minimum == 15)
        #expect(scale.step == 10)
        #expect(scale.nearest(0) == 15)
        #expect(scale.nearest(31) == 35)
    }

    @Test func barbellInPoundsUsesPoundPlates() {
        let scale = makeSettings(unit: .lb).weightScale(for: .barbell)
        #expect(scale.minimum == 45)
        #expect(scale.step == 5)
    }

    /// The promise the setup makes: every weight the wheel offers can be put on the bar.
    @Test(arguments: [
        (WeightUnit.kg, 20.0, [25.0, 20, 15, 10, 5, 2.5, 1.25]),
        (.kg, 20, [20, 10, 2, 1.25]),
        (.kg, 10, [15, 5, 2, 0.5]),
        (.kg, 7.5, [10, 2.5, 1]),
        (.lb, 45, [45, 35, 25, 10, 5, 2.5]),
        (.lb, 35, [55, 15, 1.25]),
    ])
    func everyBarbellWeightCanBeLoaded(unit: WeightUnit, bar: Double, plates: [Double]) {
        let settings = makeSettings(unit: unit)
        settings.barWeight = bar
        settings.plates = plates
        let scale = settings.weightScale(for: .barbell)

        for index in 0..<scale.count {
            let total = scale.value(at: index)
            let load = PlateCalculator.perSide(total: total, bar: bar, plates: settings.plates)
            #expect(load.remainder < 0.001, "\(total) \(unit.rawValue) on a \(bar) bar with \(plates)")
            #expect(abs(bar + load.plates.reduce(0, +) * 2 - total) < 0.001)
        }
    }

    @Test func otherEquipmentUsesTheWeightStepAndASensibleStart() {
        let settings = makeSettings()
        settings.weightStep = 2.5

        let dumbbell = settings.weightScale(for: .dumbbell)
        #expect(dumbbell.minimum == 0)
        #expect(dumbbell.step == 2.5)
        #expect(dumbbell.start == 10)
        #expect(settings.weightScale(for: .machine).start == 20)
        #expect(settings.weightScale(for: .cable).start == 10)

        let pounds = makeSettings(unit: .lb)
        pounds.weightStep = 5
        #expect(pounds.weightScale(for: .dumbbell).start == 20)
        #expect(pounds.weightScale(for: .machine).start == 40)
    }

    @Test func addedWeightOnBodyweightStartsAtNone() {
        let scale = makeSettings().weightScale(for: .bodyweight)
        #expect(scale.minimum == 0)
        #expect(scale.start == 0)
    }

    @Test func startSnapsToTheStep() {
        let settings = makeSettings()
        settings.weightStep = 3
        // 10 kg is not on a 3 kg grid, so a dumbbell opens at 9.
        #expect(settings.weightScale(for: .dumbbell).start == 9)
    }

    @Test func valuesStayClearOfFloatingPointDrift() {
        let settings = makeSettings()
        settings.weightStep = 0.25
        let scale = settings.weightScale(for: .dumbbell)
        #expect(scale.value(at: 41) == 10.25)
        #expect(scale.index(nearest: 10.25) == 41)
        #expect(scale.value(at: scale.count + 10) == scale.maximum)
    }
}

struct ExactPlateTests {
    @Test func findsAnExactMixWhenHeaviestFirstFallsShort() {
        // Heaviest first puts 2 on each side and leaves 0.5; two 1.25 plates fit exactly.
        let result = PlateCalculator.perSide(total: 25, bar: 20, plates: [20, 2, 1.25])
        #expect(result.plates == [1.25, 1.25])
        #expect(result.remainder == 0)
    }

    @Test func keepsHeaviestFirstWhenItFits() {
        let result = PlateCalculator.perSide(total: 104, bar: 20, plates: [20, 2, 1.25])
        #expect(result.plates == [20, 20, 2])
    }
}

@MainActor
struct WeightScaleUseTests {
    @Test func estimatesRoundFromTheBarNotFromZero() {
        let settings = makeSettings()
        settings.barWeight = 10
        settings.plates = [5, 2]
        // 13 kg rounds to 14: the bar and a 2 kg plate a side. A grid from zero would give 12,
        // which needs 1 kg a side.
        let weight = LoadEstimator.weight(forReps: 1, e1RM: 13, equipment: .barbell, settings: settings)
        #expect(weight == 14)
    }

    private func makeSession(_ store: TestStore) -> WorkoutSession {
        WorkoutSession(container: store.container, settings: makeSettings(), restTimer: RestTimer(defaults: throwawayDefaults(), notifies: false))
    }

    @Test func liveActivityButtonsMoveBarbellsByAPlatePair() throws {
        let store = try TestStore()
        let session = makeSession(store)
        let workout = store.activeWorkout([store.exercise("Bench Press", .chest, .barbell)], sets: 2, weightKg: 60)
        let sets = workout.sortedEntries[0].sortedSets

        session.adjustWeight(of: sets[0], bySteps: 1)

        #expect(sets[0].weightKg == 62.5)
        #expect(sets[1].weightKg == 62.5)
    }

    @Test func aBarbellSetWithoutAWeightMovesFromTheBar() throws {
        let store = try TestStore()
        let session = makeSession(store)
        let workout = store.activeWorkout([store.exercise("Squat", .legs, .barbell)], sets: 2, weightKg: 0)
        let sets = workout.sortedEntries[0].sortedSets

        session.adjustWeight(of: sets[0], bySteps: 1)
        #expect(sets[0].weightKg == 22.5)

        session.adjustWeight(of: sets[1], bySteps: -1)
        #expect(sets[1].weightKg == 20)
    }

    @Test func dumbbellsMoveByTheWeightStep() throws {
        let store = try TestStore()
        let session = makeSession(store)
        let workout = store.activeWorkout([store.exercise("Curl", .arms, .dumbbell)], sets: 1, weightKg: 12)
        let set = workout.sortedEntries[0].sortedSets[0]

        session.adjustWeight(of: set, bySteps: -2)

        #expect(set.weightKg == 11)
    }
}

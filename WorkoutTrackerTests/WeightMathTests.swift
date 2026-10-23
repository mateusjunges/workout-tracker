import Foundation
import Testing
@testable import WorkoutTracker

struct PlateCalculatorTests {
    private let plates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    @Test func loadsHeaviestPlatesFirst() {
        let result = PlateCalculator.perSide(total: 100, bar: 20, plates: plates)
        #expect(result.plates == [25, 15])
        #expect(result.remainder == 0)
    }

    @Test func reportsWeightThatCannotBeLoaded() {
        let result = PlateCalculator.perSide(total: 83, bar: 20, plates: plates)
        #expect(result.plates == [25, 5, 1.25])
        #expect(abs(result.remainder - 0.5) < 0.0001)
    }

    @Test func usesOnlyPlatesTheUserOwns() {
        let result = PlateCalculator.perSide(total: 60, bar: 20, plates: [25, 10])
        #expect(result.plates == [10, 10])
    }

    @Test func loadsNothingBelowTheBar() {
        #expect(PlateCalculator.perSide(total: 15, bar: 20, plates: plates).plates.isEmpty)
    }
}

struct OneRepMaxTests {
    @Test func singleIsTheWeightLifted() {
        #expect(WorkoutSet(order: 0, weightKg: 100, reps: 1).e1RM == 100)
    }

    @Test func multipleRepsUseTheEpleyFormula() {
        #expect(abs(WorkoutSet(order: 0, weightKg: 100, reps: 5).e1RM - 116.667) < 0.001)
    }

    @Test func zeroRepsHaveNoEstimate() {
        #expect(WorkoutSet(order: 0, weightKg: 100, reps: 0).e1RM == 0)
    }
}

@MainActor
struct LoadEstimatorTests {
    @Test func estimatesAHighRepWeightFromAStrengthSet() {
        let e1RM = WorkoutSet(order: 0, weightKg: 85, reps: 5).e1RM
        let weight = LoadEstimator.weight(forReps: 15, e1RM: e1RM, equipment: .barbell, settings: makeSettings())
        // 99.2 kg 1RM is about 66.1 kg for 15 reps, rounded to the 2.5 kg a pair of 1.25 kg plates allows.
        #expect(weight == 65)
    }

    @Test func roundsOtherEquipmentToTheWeightStep() {
        let weight = LoadEstimator.weight(forReps: 10, e1RM: 31, equipment: .dumbbell, settings: makeSettings())
        #expect(weight == 23.5)
    }

    @Test func neverSuggestsLessThanTheBar() {
        let weight = LoadEstimator.weight(forReps: 15, e1RM: 25, equipment: .barbell, settings: makeSettings())
        #expect(weight == 20)
    }

    @Test func suggestsNothingWithoutHistory() {
        #expect(LoadEstimator.weight(forReps: 8, e1RM: 0, equipment: .barbell, settings: makeSettings()) == 0)
    }

    @Test func roundsInPoundsWhenThatIsTheUnit() {
        let settings = makeSettings(unit: .lb)
        let weight = LoadEstimator.weight(forReps: 1, e1RM: settings.kilograms(fromDisplay: 226), equipment: .barbell, settings: settings)
        // The smallest pound plate is 2.5 lb, so loads move in 5 lb steps.
        #expect(settings.display(weight) == 225)
    }
}

@MainActor
struct AppSettingsTests {
    @Test func convertsBetweenKilogramsAndPounds() {
        let settings = makeSettings(unit: .lb)
        #expect(settings.display(100) == 220.46)
        #expect(abs(settings.kilograms(fromDisplay: 225) - 102.058) < 0.001)
    }

    @Test func keepsBarWeightPerUnit() {
        let settings = makeSettings()
        settings.barWeight = 15
        settings.unit = .lb
        #expect(settings.barWeight == 45)
        settings.unit = .kg
        #expect(settings.barWeight == 15)
    }

    @Test func describesThePlatesPerSide() {
        let settings = makeSettings()
        #expect(settings.plateText(forKg: 100) == "25 / 15")
        #expect(settings.plateText(forKg: 20) == "Empty bar")
        #expect(settings.plateText(forKg: 10) == nil)
    }

    @Test func describesSets() {
        let settings = makeSettings()
        #expect(settings.setText(weightKg: 60, reps: 10, equipment: .barbell) == "60 kg × 10")
        #expect(settings.setText(weightKg: 0, reps: 12, equipment: .bodyweight) == "BW × 12")
        #expect(settings.setText(weightKg: 10, reps: 8, equipment: .bodyweight) == "BW +10 kg × 8")
    }

    @Test func remembersChoicesBetweenLaunches() {
        let defaults = UserDefaults(suiteName: "tests.\(UUID().uuidString)")!
        let first = AppSettings(defaults: defaults, cloud: nil)
        first.unit = .lb
        first.restSeconds = 90
        first.plates = [45, 25, 10]

        let second = AppSettings(defaults: defaults, cloud: nil)
        #expect(second.unit == .lb)
        #expect(second.restSeconds == 90)
        #expect(second.plates == [45, 25, 10])
    }
}

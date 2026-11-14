import Foundation
import Observation

enum WeightUnit: String, CaseIterable, Identifiable {
    case kg, lb

    var id: String { rawValue }

    /// Multiplier from kilograms to this unit.
    var factor: Double { self == .kg ? 1 : 2.2046226218 }

    var defaultBar: Double { self == .kg ? 20 : 45 }
    var defaultPlates: [Double] { self == .kg ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5] }
    var allPlates: [Double] { self == .kg ? [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5] : [55, 45, 35, 25, 15, 10, 5, 2.5, 1.25] }
    var barOptions: [Double] { self == .kg ? [5, 7.5, 10, 15, 20, 25] : [15, 25, 35, 45, 55] }
    var stepOptions: [Double] { self == .kg ? [0.25, 0.5, 1, 1.25, 2.5] : [0.5, 1, 2.5, 5] }
    var defaultStep: Double { self == .kg ? 0.5 : 2.5 }
    var maxWeight: Double { self == .kg ? 400 : 900 }
}

/// User preferences, stored locally and mirrored to iCloud key-value storage so they follow
/// the user to other devices.
@Observable
final class AppSettings {
    private let defaults: UserDefaults
    /// iCloud key-value store mirroring the settings; nil keeps them on this device only.
    private let cloud: NSUbiquitousKeyValueStore?
    @ObservationIgnored private var applyingCloudValues = false

    var unit: WeightUnit {
        didSet { persist(unit.rawValue, forKey: "unit") }
    }

    var autoStartRest: Bool {
        didSet { persist(autoStartRest, forKey: "autoStartRest") }
    }

    var restSeconds: Int {
        didSet { persist(restSeconds, forKey: "restSeconds") }
    }

    /// A notification when the current phase has run its weeks. Kept on this device only, since
    /// each device asks for permission to send notifications on its own.
    var phaseReminders: Bool {
        didSet { defaults.set(phaseReminders, forKey: "phaseReminders") }
    }

    private var bars: [String: Double] {
        didSet { persist(bars, forKey: "bars") }
    }

    private var plateSets: [String: [Double]] {
        didSet { persist(plateSets, forKey: "plates") }
    }

    private var steps: [String: Double] {
        didSet { persist(steps, forKey: "steps") }
    }

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = .default) {
        self.defaults = defaults
        self.cloud = cloud
        unit = WeightUnit(rawValue: defaults.string(forKey: "unit") ?? "") ?? .kg
        autoStartRest = defaults.object(forKey: "autoStartRest") as? Bool ?? true
        restSeconds = defaults.object(forKey: "restSeconds") as? Int ?? 120
        phaseReminders = defaults.bool(forKey: "phaseReminders")
        bars = defaults.dictionary(forKey: "bars") as? [String: Double] ?? [:]
        plateSets = defaults.dictionary(forKey: "plates") as? [String: [Double]] ?? [:]
        steps = defaults.dictionary(forKey: "steps") as? [String: Double] ?? [:]

        guard let cloud else { return }
        _ = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloud,
            queue: .main
        ) { [weak self] _ in
            self?.applyCloudValues()
        }
        cloud.synchronize()
        applyCloudValues()
        uploadMissingValues()
    }

    private func persist(_ value: Any, forKey key: String) {
        defaults.set(value, forKey: key)
        if !applyingCloudValues {
            cloud?.set(value, forKey: key)
        }
    }

    /// Values changed on another device replace the local ones.
    private func applyCloudValues() {
        guard let cloud else { return }
        applyingCloudValues = true
        defer { applyingCloudValues = false }

        if let raw = cloud.string(forKey: "unit"), let value = WeightUnit(rawValue: raw), value != unit {
            unit = value
        }
        if let value = cloud.object(forKey: "autoStartRest") as? Bool, value != autoStartRest {
            autoStartRest = value
        }
        if let value = cloud.object(forKey: "restSeconds") as? Int, value != restSeconds {
            restSeconds = value
        }
        if let value = cloud.dictionary(forKey: "bars") as? [String: Double], value != bars {
            bars = value
        }
        if let value = cloud.dictionary(forKey: "plates") as? [String: [Double]], value != plateSets {
            plateSets = value
        }
        if let value = cloud.dictionary(forKey: "steps") as? [String: Double], value != steps {
            steps = value
        }
    }

    /// Settings chosen before iCloud sync existed are pushed up once.
    private func uploadMissingValues() {
        guard let cloud else { return }
        let local: [String: Any] = [
            "unit": unit.rawValue, "autoStartRest": autoStartRest, "restSeconds": restSeconds,
            "bars": bars, "plates": plateSets, "steps": steps,
        ]
        for (key, value) in local where cloud.object(forKey: key) == nil {
            cloud.set(value, forKey: key)
        }
    }

    /// Bar weight in the current display unit.
    var barWeight: Double {
        get { bars[unit.rawValue] ?? unit.defaultBar }
        set { bars[unit.rawValue] = newValue }
    }

    /// Available plates in the current display unit, heaviest first.
    var plates: [Double] {
        get { (plateSets[unit.rawValue] ?? unit.defaultPlates).sorted(by: >) }
        set { plateSets[unit.rawValue] = newValue.sorted(by: >) }
    }

    /// Increment used by the weight wheel, in the current display unit.
    var weightStep: Double {
        get { steps[unit.rawValue] ?? unit.defaultStep }
        set { steps[unit.rawValue] = newValue }
    }

    // MARK: Rest

    static let restOptions = [30, 45, 60, 75, 90, 120, 150, 180, 240, 300]

    func restText(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }

    // MARK: Conversion and formatting

    func display(_ kg: Double) -> Double {
        (kg * unit.factor * 100).rounded() / 100
    }

    func kilograms(fromDisplay value: Double) -> Double {
        value / unit.factor
    }

    func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    func weight(_ kg: Double) -> String {
        "\(number(display(kg))) \(unit.rawValue)"
    }

    /// Estimates such as e1RM, shown with at most one decimal.
    func estimate(_ kg: Double) -> String {
        "\(display(kg).formatted(.number.precision(.fractionLength(0...1)))) \(unit.rawValue)"
    }

    /// Whole numbers for totals such as workout volume.
    func volume(_ kg: Double) -> String {
        "\(display(kg).formatted(.number.precision(.fractionLength(0)))) \(unit.rawValue)"
    }

    /// "60 kg × 10", "BW × 12" or "BW +10 kg × 8".
    func setText(weightKg: Double, reps: Int, equipment: Equipment?) -> String {
        "\(load(weightKg, equipment: equipment)) × \(reps)"
    }

    func load(_ weightKg: Double, equipment: Equipment?) -> String {
        if equipment == .bodyweight {
            return weightKg > 0 ? "BW +\(weight(weightKg))" : "BW"
        }
        return weight(weightKg)
    }

    /// Per-side plate breakdown for a barbell load, e.g. "20 / 10 / 2.5".
    func plateText(forKg kg: Double) -> String? {
        let total = display(kg)
        let bar = barWeight
        if abs(total - bar) < 0.01 { return "Empty bar" }
        guard total > bar else { return nil }
        let result = PlateCalculator.perSide(total: total, bar: bar, plates: plates)
        guard !result.plates.isEmpty else { return nil }
        var text = result.plates.map(number).joined(separator: " / ")
        if result.remainder > 0.01 {
            text += "  (+\(number(result.remainder)))"
        }
        return text
    }
}

enum PlateCalculator {
    struct Result: Equatable {
        var plates: [Double]
        /// Total weight that could not be loaded with the available plates.
        var remainder: Double
    }

    static func perSide(total: Double, bar: Double, plates: [Double]) -> Result {
        var side = max(total - bar, 0) / 2
        var loaded: [Double] = []
        for plate in plates.sorted(by: >) where plate > 0 {
            while side + 0.0001 >= plate {
                loaded.append(plate)
                side -= plate
            }
        }
        return Result(plates: loaded, remainder: max(side, 0) * 2)
    }
}

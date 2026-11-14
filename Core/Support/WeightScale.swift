import Foundation

/// The weights offered for one exercise, in the display unit: the set wheel, the Digital Crown and
/// the Live Activity buttons all move along it, and estimates round to it. A barbell scale starts
/// at the bar and moves by the smallest pair of plates the user owns, so every weight it offers can
/// be loaded. Other equipment moves by the weight step from Settings.
struct WeightScale: Equatable {
    var minimum: Double
    var step: Double
    var maximum: Double
    /// Where the wheel opens for a set that has no weight yet.
    var start: Double

    var count: Int {
        max(Int(((maximum - minimum) / step + 0.0001).rounded(.down)) + 1, 1)
    }

    func value(at index: Int) -> Double {
        let clamped = min(max(index, 0), count - 1)
        // Rounded so repeated steps of 0.25 or 1.25 never drift into long decimals.
        return ((minimum + Double(clamped) * step) * 1000).rounded() / 1000
    }

    func index(nearest value: Double) -> Int {
        min(max(Int(((value - minimum) / step).rounded()), 0), count - 1)
    }

    func nearest(_ value: Double) -> Double {
        self.value(at: index(nearest: value))
    }
}

extension AppSettings {
    func weightScale(for equipment: Equipment?) -> WeightScale {
        let step = weightStep
        let maximum = unit.maxWeight
        switch equipment {
        case .barbell:
            // A load changes by at least a pair of the smallest plates, one on each side. Without any
            // plates selected nothing but the bar could be loaded, so fall back to the weight step.
            let pair = plates.min().map { $0 * 2 } ?? step
            return WeightScale(minimum: barWeight, step: pair, maximum: maximum, start: barWeight)
        case .dumbbell, .cable:
            return scale(step: step, maximum: maximum, typicalStart: unit == .kg ? 10 : 20)
        case .machine:
            return scale(step: step, maximum: maximum, typicalStart: unit == .kg ? 20 : 40)
        case .bodyweight, .other, nil:
            // Added weight on a bodyweight exercise starts at none.
            return WeightScale(minimum: 0, step: step, maximum: maximum, start: 0)
        }
    }

    private func scale(step: Double, maximum: Double, typicalStart: Double) -> WeightScale {
        var scale = WeightScale(minimum: 0, step: step, maximum: maximum, start: 0)
        scale.start = scale.nearest(typicalStart)
        return scale
    }
}

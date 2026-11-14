import SwiftUI

/// Bottom sheet for logging a set's weight and reps with wheel pickers.
struct SetLoggerSheet: View {
    let set: WorkoutSet
    let exercise: Exercise?
    let setNumber: Int
    let onSave: (Double, Int) -> Void
    var onUndo: (() -> Void)?

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var weightIndex = 0
    @State private var reps: Int
    @State private var initialIndex = 0

    init(
        set: WorkoutSet,
        exercise: Exercise?,
        setNumber: Int,
        onSave: @escaping (Double, Int) -> Void,
        onUndo: (() -> Void)? = nil
    ) {
        self.set = set
        self.exercise = exercise
        self.setNumber = setNumber
        self.onSave = onSave
        self.onUndo = onUndo
        _reps = State(initialValue: set.reps)
    }

    private var equipment: Equipment? { exercise?.equipment }
    /// From the bar in steps of the smallest plate pair on a barbell, so every weight can be loaded.
    private var scale: WeightScale { settings.weightScale(for: equipment) }

    private var weightKg: Double {
        // Keep the stored value untouched when the wheel was not moved, avoiding unit conversion drift.
        weightIndex == initialIndex
            ? set.weightKg
            : settings.kilograms(fromDisplay: scale.value(at: weightIndex))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CircleIconButton(systemName: "xmark", size: 56) { dismiss() }
                    .accessibilityLabel("Cancel")
                Spacer()
                VStack(spacing: 2) {
                    Text(exercise?.name ?? "Set")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("Set \(setNumber)")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                CircleIconButton(systemName: "checkmark", prominent: true, size: 56) {
                    onSave(weightKg, reps)
                    dismiss()
                }
                .accessibilityLabel("Log set")
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            summary
                .padding(.top, 28)

            Text(plateText ?? " ")
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Theme.tertiaryText)
                .padding(.top, 6)

            HStack(spacing: 0) {
                wheel(title: equipment == .bodyweight ? "Added \(settings.unit.rawValue)" : settings.unit.rawValue) {
                    Picker("Weight", selection: $weightIndex) {
                        let scale = scale
                        ForEach(0..<scale.count, id: \.self) { index in
                            Text(settings.number(scale.value(at: index))).tag(index)
                        }
                    }
                }
                wheel(title: "reps") {
                    Picker("Reps", selection: $reps) {
                        ForEach(0...100, id: \.self) { value in
                            Text("\(value)").tag(value)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if set.isDone, let onUndo {
                Button("Mark as not done") {
                    onUndo()
                    dismiss()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.secondaryText)
                .padding(.top, 4)
            }

            Spacer(minLength: 0)
        }
        .onAppear {
            let scale = scale
            let current = settings.display(set.weightKg)
            // A set without a weight yet opens where the scale starts, the bar on a barbell, and logs
            // that weight unless the wheel moves. A weight off the scale snaps to the nearest one.
            weightIndex = scale.index(nearest: set.weightKg > 0 ? current : scale.start)
            initialIndex = set.weightKg > 0 && abs(scale.value(at: weightIndex) - current) < 0.001 ? weightIndex : -1
        }
        .sensoryFeedback(.selection, trigger: reps)
        .presentationDetents([.height(540)])
        .presentationBackground(Theme.card)
        .presentationCornerRadius(44)
    }

    private var summary: some View {
        let load = settings.load(weightKg, equipment: equipment)
        return Text("\(Text(load)) \(Text("×").foregroundStyle(Theme.secondaryText)) \(Text("\(reps)"))")
            .font(.system(size: 44, weight: .medium))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 24)
            .contentTransition(.numericText())
            .animation(.snappy, value: reps)
            .animation(.snappy, value: weightIndex)
    }

    private var plateText: String? {
        guard equipment == .barbell else { return nil }
        return settings.plateText(forKg: weightKg).map { $0 == "Empty bar" ? $0 : "Per side: \($0)" }
    }

    private func wheel<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Theme.tertiaryText)
            content()
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .frame(height: 230)
                .clipped()
        }
    }
}

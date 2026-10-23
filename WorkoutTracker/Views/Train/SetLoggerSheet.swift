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

    private var step: Double { settings.weightStep }
    private var maxIndex: Int { Int(settings.unit.maxWeight / step) }
    private var equipment: Equipment? { exercise?.equipment }

    private var weightKg: Double {
        // Keep the stored value untouched when the wheel was not moved, avoiding unit conversion drift.
        weightIndex == initialIndex
            ? set.weightKg
            : settings.kilograms(fromDisplay: Double(weightIndex) * step)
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
                        ForEach(0...maxIndex, id: \.self) { index in
                            Text(settings.number(Double(index) * step)).tag(index)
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
            let index = Int((settings.display(set.weightKg) / step).rounded())
            weightIndex = min(max(index, 0), maxIndex)
            initialIndex = abs(Double(weightIndex) * step - settings.display(set.weightKg)) < 0.001 ? weightIndex : -1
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

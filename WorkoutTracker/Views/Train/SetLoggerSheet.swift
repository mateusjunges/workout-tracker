import SwiftUI

/// Bottom sheet for logging a set's weight and reps.
struct SetLoggerSheet: View {
    let set: WorkoutSet
    let exercise: Exercise?
    let setNumber: Int
    let onSave: (Double, Int) -> Void
    var onUndo: (() -> Void)?

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showWeightWheel = false
    @State private var showRepWheel = false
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
                    (exercise.map { Text($0.displayName) } ?? Text("Set"))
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

            if equipment == .barbell {
                barbellControls
            } else {
                summary.padding(.top, 28)
                    .padding(.bottom, 24)
                HStack(spacing: 0) {
                    wheel(title: equipment == .bodyweight ? Text("Added \(settings.unit.rawValue)") : Text(verbatim: settings.unit.rawValue)) {
                        weightPicker
                    }
                    wheel(title: Text("reps", comment: "Title above the reps wheel")) {
                        repPicker
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }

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
        .presentationDetents([.height(equipment == .barbell ? (set.isDone ? 618 : 586) : 540)])
        .presentationBackground(equipment == .barbell ? Color(white: 0.035) : Theme.card)
        .presentationCornerRadius(44)
    }

    private var weightPicker: some View {
        Picker("Weight", selection: $weightIndex) {
            let scale = scale
            ForEach(0..<scale.count, id: \.self) { index in
                Text(settings.number(scale.value(at: index))).tag(index)
            }
        }
    }

    private var repPicker: some View {
        Picker("Reps", selection: $reps) {
            ForEach(0...100, id: \.self) { value in
                Text("\(value)").tag(value)
            }
        }
    }

    private var barbellControls: some View {
        let load = settings.display(weightKg)
        let stack = PlateCalculator.perSide(total: load, bar: settings.barWeight, plates: settings.plates)
        return VStack(spacing: 0) {
            BarbellView(plates: stack.plates, unit: settings.unit)
                .frame(minHeight: 76, idealHeight: 208, maxHeight: 208)
                .padding(.top, 8)
            Text(plateText ?? " ")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 24)
                .padding(.top, 6)

            Button { showWeightWheel = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: settings.number(load))
                        .font(.system(size: 80, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .tracking(-2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .contentTransition(.numericText(value: load))
                    Text(verbatim: settings.unit.rawValue)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                .padding(.horizontal, 24)
                .frame(height: 94)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: load)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Weight")
            .accessibilityValue(settings.weight(weightKg))
            .popover(isPresented: $showWeightWheel) {
                pickerPopup(title: Text("Weight")) { weightPicker }
            }
            .padding(.top, 8)

            BarbellDial(scale: scale, selection: $weightIndex)
                .padding(.top, 8)

            HStack(spacing: 4) {
                CircleIconButton(systemName: "minus", size: 48) { reps -= 1 }
                    .disabled(reps <= 0)
                    .accessibilityLabel("Fewer reps")
                Button { showRepWheel = true } label: {
                    Text("\(reps) reps")
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(.snappy, value: reps)
                        .frame(minWidth: 116, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showRepWheel) {
                    pickerPopup(title: Text("Reps")) { repPicker }
                }
                CircleIconButton(systemName: "plus", size: 48) { reps += 1 }
                    .disabled(reps >= 100)
                    .accessibilityLabel("More reps")
            }
            .padding(5)
            .background(Theme.card, in: Capsule())
            .padding(.vertical, 6)
        }
    }

    private func pickerPopup<Content: View>(title: Text, @ViewBuilder content: () -> Content) -> some View {
        wheel(title: title, content: content)
            .frame(width: 180)
            .padding(.vertical)
            .presentationCompactAdaptation(.popover)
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
        let emptyBar = String(localized: "Empty bar", bundle: .app, locale: .app)
        return settings.plateText(forKg: weightKg).map { plates in
            plates == emptyBar ? plates : String(localized: "Per side: \(plates)", bundle: .app, locale: .app)
        }
    }

    private func wheel<Content: View>(title: Text, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            title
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

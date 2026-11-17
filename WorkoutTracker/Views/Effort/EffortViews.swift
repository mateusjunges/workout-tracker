import SwiftUI

/// The 0 to 10 scale as a row of bars that grow with the effort. Tapping a bar or its number picks
/// it; with VoiceOver it is one adjustable control.
struct EffortScale: View {
    @Binding var effort: Int?
    var height: CGFloat = 60
    var isInteractive = true

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(SessionEffort.range, id: \.self) { value in
                cell(value)
            }
        }
        .animation(.snappy(duration: 0.25), value: effort)
        .sensoryFeedback(.selection, trigger: effort) { _, new in isInteractive && new != nil }
        .accessibilityElement()
        .accessibilityLabel("Effort")
        .accessibilityValue(accessibilityValue)
        .accessibilityAdjustableAction { direction in
            guard isInteractive else { return }
            switch direction {
            case .increment: effort = min((effort ?? -1) + 1, SessionEffort.range.upperBound)
            case .decrement: effort = max((effort ?? 1) - 1, SessionEffort.range.lowerBound)
            @unknown default: break
            }
        }
    }

    private var accessibilityValue: String {
        guard let effort else { return String(localized: "Not rated", bundle: .app, locale: .app) }
        return String(localized: "\(effort) of 10, \(SessionEffort.label(for: effort))", bundle: .app, locale: .app)
    }

    private func cell(_ value: Int) -> some View {
        let isFilled = effort.map { value <= $0 } ?? false
        let isSelected = effort == value
        return VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(isFilled ? Theme.accent.opacity(isSelected ? 1 : 0.55) : Theme.raised)
                .frame(height: barHeight(value))
            if isInteractive {
                Text(verbatim: "\(value)")
                    .font(.caption2.weight(isSelected ? .bold : .medium).monospacedDigit())
                    .foregroundStyle(isSelected ? Theme.accent : Theme.tertiaryText)
            }
        }
        .padding(.horizontal, isInteractive ? 2 : 1.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // The whole column is the target, so a narrow bar is still easy to hit.
        .contentShape(Rectangle())
        .onTapGesture {
            guard isInteractive else { return }
            effort = value
        }
        .frame(height: height + (isInteractive ? 20 : 0))
    }

    private func barHeight(_ value: Int) -> CGFloat {
        let lowest = height * 0.22
        return lowest + (height - lowest) * CGFloat(value) / CGFloat(SessionEffort.range.upperBound)
    }
}

/// The optional context chips, three to a row.
struct FeelingGrid: View {
    @Binding var feelings: [SessionFeeling]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(SessionFeeling.allCases) { feeling in
                let isOn = feelings.contains(feeling)
                Button {
                    if isOn { feelings.removeAll { $0 == feeling } } else { feelings.append(feeling) }
                } label: {
                    // Two lines rather than shrinking, for longer translations and larger text sizes.
                    Text(feeling.title)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(isOn ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .padding(.horizontal, 6)
                        .background(isOn ? Theme.accent : Theme.raised, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: feelings)
    }
}

/// Rating, feelings and note. Feelings and the note show once there is a rating unless
/// `showsDetails` is set, so the prompt after a workout is a single row of numbers.
struct EffortEditor: View {
    @Binding var effort: Int?
    @Binding var feelings: [SessionFeeling]
    @Binding var note: String
    let duration: TimeInterval
    var showsDetails = false

    @FocusState private var noteFocused: Bool

    private var detailsShown: Bool {
        showsDetails || effort != nil || !feelings.isEmpty || !note.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("How hard was this workout?")
                    .font(.headline)
                Text("Rate the whole session, not the last set.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }

            EffortScale(effort: $effort)

            HStack(alignment: .firstTextBaseline) {
                if let effort {
                    Text("\(effort) · \(SessionEffort.label(for: effort))")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .contentTransition(.numericText())
                    Spacer(minLength: 8)
                    Text("Load \(SessionEffort.load(effort: effort, duration: duration), format: .number)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .contentTransition(.numericText())
                } else {
                    (showsDetails ? Text("Tap a number.") : Text("Tap a number. You can skip this."))
                        .font(.subheadline)
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .animation(.snappy, value: effort)

            if detailsShown {
                VStack(alignment: .leading, spacing: 12) {
                    FeelingGrid(feelings: $feelings)
                    noteField
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.snappy, value: detailsShown)
    }

    private var noteField: some View {
        TextField("Add a note", text: $note, axis: .vertical)
            .lineLimit(1...4)
            .focused($noteFocused)
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            // A note is a line or two: return closes the keyboard instead of starting a new line.
            .onChange(of: note) { _, text in
                guard text.contains("\n") else { return }
                note = text.replacingOccurrences(of: "\n", with: "")
                noteFocused = false
            }
    }
}

extension Workout {
    /// Bindings that write straight to the workout, for the summary after a workout.
    var effortBinding: Binding<Int?> {
        Binding(get: { self.effort }, set: { self.rate($0) })
    }

    var feelingsBinding: Binding<[SessionFeeling]> {
        Binding(get: { self.feelings }, set: { self.feelings = $0 })
    }

    var noteBinding: Binding<String> {
        Binding(get: { self.note ?? "" }, set: { self.setNote($0) })
    }
}

/// Edits the rating of a finished workout, from History or the training load page. Changes apply
/// only when saved.
struct EffortSheet: View {
    let workout: Workout

    @Environment(\.dismiss) private var dismiss

    @State private var effort: Int?
    @State private var feelings: [SessionFeeling]
    @State private var note: String

    init(workout: Workout) {
        self.workout = workout
        _effort = State(initialValue: workout.effort)
        _feelings = State(initialValue: workout.feelings)
        _note = State(initialValue: workout.note ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    CircleIconButton(systemName: "xmark", size: 56) { dismiss() }
                        .accessibilityLabel("Cancel")
                    Spacer()
                    VStack(spacing: 2) {
                        Text(workout.displayName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text("\(workout.startedAt, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)) · \(workout.durationText)")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    CircleIconButton(systemName: "checkmark", prominent: true, size: 56) { save() }
                        .accessibilityLabel("Save")
                }

                EffortEditor(effort: $effort, feelings: $feelings, note: $note, duration: workout.duration, showsDetails: true)

                if workout.isRated || effort != nil {
                    Button("Clear rating") {
                        effort = nil
                        feelings = []
                        note = ""
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(580), .large])
        .presentationBackground(Theme.card)
        .presentationCornerRadius(44)
    }

    private func save() {
        workout.rate(effort)
        workout.feelings = feelings
        workout.setNote(note)
        try? workout.modelContext?.save()
        dismiss()
    }
}

/// How a finished workout felt, on its History page. Tapping it edits the rating.
struct EffortCard: View {
    let workout: Workout
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Effort")
                        .font(.headline)
                    Spacer()
                    (workout.isRated ? Text("Edit") : Text("Rate"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                if let effort = workout.effort {
                    rated(effort)
                } else {
                    Text("Rate how hard it felt to add it to your training load.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                }
                if let note = workout.note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(Color(white: 0.85))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(workout.isRated ? Text("Edits the rating") : Text("Rates the workout"))
    }

    private var accessibilityText: String {
        guard let effort = workout.effort else { return String(localized: "Effort, not rated", bundle: .app, locale: .app) }
        var parts = [String(localized: "Effort \(effort) of 10, \(SessionEffort.label(for: effort))", bundle: .app, locale: .app)]
        if let load = workout.sessionLoad {
            parts.append(String(localized: "load \(load.formatted(.number.locale(.app)))", bundle: .app, locale: .app))
        }
        if !workout.feelings.isEmpty { parts.append(workout.feelings.map(\.title).joined(separator: ", ")) }
        if let note = workout.note { parts.append(note) }
        return parts.joined(separator: ". ")
    }

    private func rated(_ effort: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Text(verbatim: "\(effort)").font(.system(size: 40, weight: .bold)))\(Text(verbatim: " / 10").font(.subheadline).foregroundStyle(Theme.secondaryText))")
                        .monospacedDigit()
                    Text(SessionEffort.label(for: effort))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 8)
                if let load = workout.sessionLoad {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(load, format: .number)
                            .font(.title3.weight(.semibold).monospacedDigit())
                        Text("load")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
            EffortScale(effort: .constant(effort), height: 22, isInteractive: false)
            if !workout.feelings.isEmpty {
                Text(workout.feelings.map(\.title).joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

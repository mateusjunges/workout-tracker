import SwiftData
import SwiftUI

/// A step of a phase plan being edited, before it is saved to a program.
struct DraftStep: Identifiable {
    let id = UUID()
    var phase: Phase
    var weeks: Int

    static func drafts(from program: Program?) -> [DraftStep] {
        (program?.sortedSteps ?? []).compactMap { step in
            step.phase.map { DraftStep(phase: $0, weeks: step.weeks) }
        }
    }
}

/// Form section for the ordered phases a program plans to follow.
struct PhasePlanSection: View {
    @Binding var steps: [DraftStep]
    /// Index of the step being followed, marked as current.
    var currentIndex: Int?

    @Query(sort: \Phase.order) private var phases: [Phase]

    var body: some View {
        Section {
            ForEach($steps) { $step in
                let index = steps.firstIndex { $0.id == step.id } ?? 0
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.phase.displayName)
                        Group {
                            if index == currentIndex {
                                Text("Current · \(step.phase.scheme)")
                            } else {
                                Text(step.phase.scheme)
                            }
                        }
                            .font(.caption)
                            .foregroundStyle(index == currentIndex ? Theme.accent : Theme.secondaryText)
                    }
                    Spacer()
                    Stepper("\(step.weeks) wk", value: $step.weeks, in: 1...16)
                        .fixedSize()
                        .monospacedDigit()
                }
                .swipeActions {
                    Button("Remove", role: .destructive) {
                        steps.removeAll { $0.id == step.id }
                    }
                    .tint(.red)
                }
            }
            .onMove { steps.move(fromOffsets: $0, toOffset: $1) }

            Menu {
                ForEach(phases) { phase in
                    Button("\(phase.displayName) · \(phase.scheme)") {
                        steps.append(DraftStep(phase: phase, weeks: steps.last?.weeks ?? 4))
                    }
                }
            } label: {
                Label("Add phase", systemImage: "plus")
            }
        } header: {
            Text("Phase plan")
        } footer: {
            steps.isEmpty
                ? Text("Without a plan every phase is available and you switch whenever you like. Add phases to plan an order, for example Strength, Hypertrophy, Strength.")
                : Text("Only these phases are offered in this program. When a phase reaches its weeks you are offered the next one; you can still switch at any time. Long press and drag to reorder.")
        }
    }
}

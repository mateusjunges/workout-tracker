import SwiftData
import SwiftUI

/// Switches the active program to another phase, following its plan or picking any phase.
struct PhasePickerSheet: View {
    @Bindable var program: Program

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Phase.order) private var phases: [Phase]

    @State private var editing: Phase?
    @State private var creating = false
    @State private var editingPlan = false

    private var plannedPhases: [Phase] {
        program.sortedSteps.compactMap(\.phase)
    }

    var body: some View {
        NavigationStack {
            List {
                if program.sortedSteps.isEmpty {
                    Section {
                        ForEach(phases) { phaseRow($0) }
                    } header: {
                        Text("Phase")
                    } footer: {
                        Text("Switching starts the new phase today. Add a phase plan to this program to set an order.")
                    }

                    Section {
                        Stepper("Suggest switching after \(program.phaseWeeks) weeks", value: $program.phaseWeeks, in: 1...12)
                            .listRowBackground(Theme.card)
                    }
                } else {
                    Section {
                        ForEach(Array(program.sortedSteps.enumerated()), id: \.element.persistentModelID) { index, step in
                            stepRow(step, index: index)
                        }
                    } header: {
                        Text("Plan")
                    } footer: {
                        Text("Tap a step to start it today. Weights come from the last time you did each exercise in that phase.")
                    }

                    let others = phases.filter { phase in !plannedPhases.contains { $0 === phase } }
                    if !others.isEmpty {
                        Section("Other phases") {
                            ForEach(others) { phaseRow($0) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Switch phase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Edit plan", systemImage: "list.number") { editingPlan = true }
                    Button("New phase", systemImage: "plus") { creating = true }
                }
            }
            .sheet(item: $editing) { phase in
                PhaseFormSheet(phase: phase)
            }
            .sheet(isPresented: $creating) {
                PhaseFormSheet(phase: nil)
            }
            .sheet(isPresented: $editingPlan) {
                ProgramFormSheet(program: program)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func stepRow(_ step: PhaseStep, index: Int) -> some View {
        let current = program.currentStepIndex
        let isCurrent = index == current
        let isDone = current.map { index < $0 } ?? false
        return Button {
            program.startStep(at: index)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isDone ? "checkmark.circle.fill" : isCurrent ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isDone || isCurrent ? Theme.accent : Theme.tertiaryText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.phase?.displayName ?? String(localized: "Phase", bundle: .app, locale: .app))
                        .foregroundStyle(isDone ? Theme.secondaryText : .white)
                    Text("\(step.phase?.scheme ?? "") · \(counted(step.weeks, .weeks))")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if isCurrent {
                    Text("Week \(program.currentPhaseWeek)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.card)
    }

    private func phaseRow(_ phase: Phase) -> some View {
        Button {
            program.switchPhase(to: phase)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(phase.displayName)
                        .foregroundStyle(.white)
                    Text("\(phase.scheme) by default")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if phase === program.currentPhase {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.card)
        .swipeActions {
            Button("Edit") { editing = phase }
                .tint(Theme.raised)
        }
    }
}

struct PhaseFormSheet: View {
    let phase: Phase?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Phase.order) private var phases: [Phase]

    @State private var name = ""
    @State private var sets = 3
    @State private var reps = 10
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    Stepper("\(sets) sets", value: $sets, in: 1...10)
                    Stepper("\(reps) reps", value: $reps, in: 1...50)
                } footer: {
                    Text("The default for every exercise in this phase. Routines can override single exercises.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(phase == nil ? Text("New phase") : Text("Edit phase"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded, let phase else { return }
                loaded = true
                name = phase.displayName
                sets = phase.sets
                reps = phase.reps
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let phase {
            let edited = BuiltInName.edited(trimmed, stored: phase.name)
            if edited != phase.name { phase.name = edited }
            phase.sets = sets
            phase.reps = reps
        } else {
            let phase = Phase(name: trimmed, sets: sets, reps: reps, order: (phases.map(\.order).max() ?? -1) + 1)
            context.insert(phase)
        }
        dismiss()
    }
}

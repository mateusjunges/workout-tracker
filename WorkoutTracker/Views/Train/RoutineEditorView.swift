import SwiftData
import SwiftUI

struct RoutineEditorView: View {
    @Bindable var routine: Routine

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @Query(sort: \Phase.order) private var phases: [Phase]
    @State private var showingPicker = false
    @State private var replacing: RoutineItem?
    @State private var confirmingDelete = false
    /// Set when the day is deleted; the deletion happens once the editor has closed.
    @State private var deleteOnClose = false
    /// Phase whose sets and reps are shown and edited; defaults to the program's current phase.
    @State private var phaseID: PersistentIdentifier?
    @FocusState private var nameFocused: Bool
    /// The name field is focused once, when a new day opens, and never again on its own.
    @State private var didFocusName = false

    private var items: [RoutineItem] { routine.sortedItems }

    /// The program's planned phases, or every phase when it has no plan.
    private var availablePhases: [Phase] {
        routine.program?.phasesInUse(from: phases) ?? phases
    }

    private var phase: Phase? {
        let available = availablePhases
        return available.first { $0.persistentModelID == phaseID }
            ?? available.first { $0 === routine.program?.currentPhase }
            ?? available.first
    }

    var body: some View {
        List {
            Section {
                TextField("Day name, like Chest", text: nameBinding)
                    .font(.title3.weight(.semibold))
                    .focused($nameFocused)
                    .listRowBackground(Theme.card)
            }

            if availablePhases.count > 1 {
                Section {
                    Picker("Phase", selection: Binding(get: { phase?.persistentModelID }, set: { phaseID = $0 })) {
                        ForEach(availablePhases) { phase in
                            Text(phase.displayName).tag(Optional(phase.persistentModelID))
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    if let phase {
                        Text("Sets and reps for the \(phase.displayName.lowercased()) phase. Exercises follow its default of \(phase.scheme) unless you change them here.")
                    }
                }
            } else if let phase {
                Section {
                    EmptyView()
                } footer: {
                    Text("Sets and reps for the \(phase.displayName.lowercased()) phase, the only phase in this program's plan. Exercises follow its default of \(phase.scheme) unless you change them here.")
                }
            }

            Section {
                ForEach(items) { item in
                    let group = SetGroups.group(containing: item, in: items)
                    let pairedWithNext = SetGroups.isPairedWithNext(item, in: items)
                    RoutineItemRow(
                        item: item,
                        groupName: group.count > 1 ? SetGroups.name(forCount: group.count) : nil,
                        isPairedWithNext: pairedWithNext,
                        canPair: item !== items.last,
                        phase: phase,
                        onReplace: {
                            nameFocused = false
                            replacing = item
                        },
                        onTargetsChange: { sets, reps in setTargets(item, sets: sets, reps: reps) }
                    ) {
                        if pairedWithNext {
                            SetGroups.splitFromNext(item, in: items)
                        } else {
                            SetGroups.pairWithNext(item, in: items)
                        }
                    }
                    .listRowBackground(
                        Theme.card.overlay(alignment: .leading) {
                            if group.count > 1 {
                                Rectangle().fill(Theme.accent).frame(width: 4)
                            }
                        }
                    )
                    .swipeActions {
                        Button("Delete", role: .destructive) { delete(item) }
                            .tint(.red)
                    }
                }
                .onMove { source, destination in
                    var current = items
                    current.move(fromOffsets: source, toOffset: destination)
                    renumber(current)
                }

                Button {
                    // Focus left on the name would come back with the keyboard when the picker
                    // closes, covering the exercises just added.
                    nameFocused = false
                    showingPicker = true
                } label: {
                    Label("Add exercises", systemImage: "plus")
                        .foregroundStyle(Theme.accent)
                }
                .listRowBackground(Theme.card)
            } header: {
                Text("Exercises")
            } footer: {
                if !items.isEmpty {
                    Text("Tap an exercise to replace it with another for the same muscle. The link button pairs an exercise with the next one as a biset. Long press and drag to reorder.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(routine.name.isEmpty ? Text("New day") : Text(routine.displayName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                // Only days of the current program can be trained; past programs are for reference.
                if routine.program?.isActive ?? true {
                    Button("Start") {
                        WorkoutBuilder.start(routine: routine, in: context)
                        dismiss()
                        router.tab = .train
                    }
                    .disabled(routine.sortedItems.isEmpty)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Delete day", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            }
        }
        .confirmationDialog("Delete \(routine.displayName)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete day", role: .destructive) {
                deleteOnClose = true
                dismiss()
            }
        } message: {
            Text("Workouts already logged for this day stay in History.")
        }
        .sheet(isPresented: $showingPicker) {
            ExercisePickerView { exercises in
                var order = (routine.sortedItems.map(\.order).max() ?? -1) + 1
                for exercise in exercises {
                    let item = RoutineItem(order: order)
                    context.insert(item)
                    item.routine = routine
                    item.exercise = exercise
                    order += 1
                }
            }
        }
        .sheet(item: $replacing) { item in
            ExercisePickerView(
                title: item.exercise.map { String(localized: "Replace \($0.displayName)", bundle: .app, locale: .app) }
                    ?? String(localized: "Replace exercise", bundle: .app, locale: .app),
                singleSelection: true,
                muscle: item.exercise?.muscle
            ) { exercises in
                if let exercise = exercises.first { item.exercise = exercise }
            }
        }
        .onAppear {
            guard !didFocusName else { return }
            didFocusName = true
            if routine.name.isEmpty && routine.sortedItems.isEmpty { nameFocused = true }
        }
        .onDisappear(perform: cleanUp)
    }

    /// The day's name in the app's language. A built-in name left as it was stays stored in English,
    /// so it keeps following the language.
    private var nameBinding: Binding<String> {
        Binding(
            get: { routine.name.isEmpty ? "" : BuiltInName.localized(routine.name) },
            set: { text in
                if text != BuiltInName.localized(routine.name) { routine.name = text }
            }
        )
    }

    /// Stores an override for the selected phase, or removes it when the values match the default.
    private func setTargets(_ item: RoutineItem, sets: Int, reps: Int) {
        guard let phase else { return }
        let existing = item.override(for: phase)
        if sets == phase.sets && reps == phase.reps {
            if let existing { context.delete(existing) }
        } else if let existing {
            existing.sets = sets
            existing.reps = reps
        } else {
            let override = PhaseOverride(sets: sets, reps: reps)
            context.insert(override)
            override.item = item
            override.phase = phase
        }
    }

    private func delete(_ item: RoutineItem) {
        let remaining = items.filter { $0 !== item }
        context.delete(item)
        renumber(remaining)
    }

    private func renumber(_ ordered: [RoutineItem]) {
        for (index, item) in ordered.enumerated() { item.order = index }
        SetGroups.normalize(ordered)
    }

    private func cleanUp() {
        if deleteOnClose {
            let remaining = (routine.program?.sortedRoutines ?? []).filter { $0 !== routine }
            context.delete(routine)
            for (order, day) in remaining.enumerated() { day.order = order }
            try? context.save()
            return
        }
        let name = routine.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty && routine.sortedItems.isEmpty {
            context.delete(routine)
        } else if name.isEmpty {
            routine.name = String(localized: "Untitled day", bundle: .app, locale: .app)
        } else if name != routine.name {
            routine.name = name
        }
    }
}

private struct RoutineItemRow: View {
    @Bindable var item: RoutineItem
    let groupName: String?
    let isPairedWithNext: Bool
    let canPair: Bool
    let phase: Phase?
    let onReplace: () -> Void
    let onTargetsChange: (Int, Int) -> Void
    let onToggleLink: () -> Void

    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button(action: onReplace) {
                    HStack(spacing: 6) {
                        Text(item.exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.exercise.map { Text("Replace \($0.displayName)") } ?? Text("Replace exercise"))
                if let groupName {
                    Text(groupName)
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 0)
                if let phase, item.override(for: phase) != nil {
                    Button {
                        onTargetsChange(phase.sets, phase.reps)
                    } label: {
                        // Its own key: "Custom" also names a made up phase, which is feminine in Portuguese.
                        Label(String(localized: "Custom (targets)", defaultValue: "Custom", bundle: .app, locale: .app), systemImage: "arrow.uturn.backward")
                            .font(.caption2.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Reset to the phase default")
                }
            }
            let targets = item.targets(for: phase)
            HStack(spacing: 12) {
                counter(.sets, value: Binding(get: { targets.sets }, set: { onTargetsChange($0, targets.reps) }), range: 1...20)
                counter(.reps, value: Binding(get: { targets.reps }, set: { onTargetsChange(targets.sets, $0) }), range: 1...100)
                Spacer(minLength: 0)
                if canPair {
                    Button(action: onToggleLink) {
                        Image(systemName: "link")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isPairedWithNext ? Color.black : Theme.secondaryText)
                            .frame(width: 36, height: 32)
                            .background(isPairedWithNext ? Theme.accent : Theme.raised, in: Capsule())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(isPairedWithNext ? Text("Unpair from next exercise") : Text("Pair with next exercise"))
                }
            }
            restMenu
        }
        .padding(.vertical, 4)
    }

    /// Rest after each set of this exercise, or the default from settings.
    private var restMenu: some View {
        Menu {
            Picker("Rest", selection: Binding(get: { item.restSeconds ?? 0 }, set: { item.restSeconds = $0 == 0 ? nil : $0 })) {
                Text("Default (\(settings.restText(settings.restSeconds)))").tag(0)
                ForEach(AppSettings.restOptions, id: \.self) { seconds in
                    Text(settings.restText(seconds)).tag(seconds)
                }
            }
        } label: {
            Label("Rest \(settings.restText(item.restSeconds ?? settings.restSeconds))", systemImage: "timer")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(item.restSeconds == nil ? Theme.secondaryText : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.raised, in: Capsule())
        }
        .accessibilityLabel("Rest time")
    }

    private enum CounterUnit { case sets, reps }

    private func counter(_ unit: CounterUnit, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        let count = value.wrappedValue
        return HStack(spacing: 0) {
            Button {
                value.wrappedValue = max(value.wrappedValue - 1, range.lowerBound)
            } label: {
                Image(systemName: "minus").frame(width: 34, height: 32)
            }
            Group {
                switch unit {
                case .sets: Text("\(count) sets")
                case .reps: Text("\(count) reps")
                }
            }
            .font(.subheadline.monospacedDigit())
            .frame(minWidth: 64)
            Button {
                value.wrappedValue = min(value.wrappedValue + 1, range.upperBound)
            } label: {
                Image(systemName: "plus").frame(width: 34, height: 32)
            }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white)
        .background(Theme.raised, in: Capsule())
    }
}

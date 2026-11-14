import SwiftData
import SwiftUI

// MARK: - Starting a program

struct NextProgramSheet: View {
    let current: Program?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ProgramBuilder.suggestedName()
    @State private var weeks: Int
    @State private var copyRoutines = true
    @State private var plan: [DraftStep]

    init(current: Program?) {
        self.current = current
        _weeks = State(initialValue: current?.plannedWeeks ?? 12)
        _plan = State(initialValue: DraftStep.drafts(from: current))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    Stepper("\(weeks) weeks", value: $weeks, in: 2...52)
                } footer: {
                    Text("The length is a target, not a deadline. The program ends when you start the next one.")
                }

                PhasePlanSection(steps: $plan)

                if let current {
                    Section {
                        Toggle("Copy current routines", isOn: $copyRoutines)
                    } footer: {
                        Text(copyRoutines
                            ? "Copies keep the days, exercises, overrides and bisets. Replace the exercises that change in each day. \(current.name) is archived with its history."
                            : "The new program starts without days. \(current.name) is archived with its history.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(current == nil ? "Start a program" : "Next program")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        ProgramBuilder.startNextProgram(
                            name: trimmed.isEmpty ? ProgramBuilder.suggestedName() : trimmed,
                            plannedWeeks: weeks,
                            plan: plan.map { ($0.phase, $0.weeks) },
                            copyingRoutines: copyRoutines,
                            in: context
                        )
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ProgramFormSheet: View {
    @Bindable var program: Program
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var plan: [DraftStep] = []
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $program.name)
                    DatePicker("Started", selection: $program.startedAt, displayedComponents: .date)
                    Stepper("\(program.plannedWeeks) weeks planned", value: $program.plannedWeeks, in: 2...52)
                }
                if let endedAt = program.endedAt {
                    Section {
                        LabeledContent("Ended", value: endedAt.formatted(date: .abbreviated, time: .omitted))
                    }
                }

                PhasePlanSection(steps: $plan, currentIndex: program.currentStepIndex)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Edit program")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let trimmed = program.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let name = trimmed.isEmpty ? "Program" : trimmed
                        if name != program.name { program.name = name }
                        program.setPlan(plan.map { ($0.phase, $0.weeks) }, in: context)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                plan = DraftStep.drafts(from: program)
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - All programs

/// The Programs tab: every program, current and past, each with its own page. On a wide display,
/// as on the open inner display of iPhone Duo, the list and the open program sit side by side.
struct ProgramsTab: View {
    @Query(filter: #Predicate<Program> { $0.endedAt == nil }) private var activePrograms: [Program]
    @Query private var programs: [Program]
    @Environment(AppRouter.self) private var router
    @State private var creating = false
    /// The open program, kept above the split view so folding and unfolding keep it.
    @SceneStorage("programs.selection") private var selectionID: String?
    @State private var columnVisibility = NavigationSplitViewVisibility.all
    /// Days and workouts opened from the program, inside the detail column.
    @State private var detailPath = NavigationPath()

    private var selection: Binding<UUID?> { Binding(storage: $selectionID) }

    private var selectedProgram: Program? {
        guard let id = selection.wrappedValue else { return nil }
        return programs.first { $0.uuid == id }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            ProgramListView(selection: selection)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New program", systemImage: "plus") { creating = true }
                    }
                }
        } detail: {
            NavigationStack(path: $detailPath) {
                Group {
                    if let program = selectedProgram {
                        ProgramDetailView(program: program)
                    } else {
                        ContentUnavailableView(
                            "No program selected",
                            systemImage: "square.stack.3d.up",
                            description: Text("Pick a program to see its days and how it went.")
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.background)
                    }
                }
                .navigationDestination(for: Routine.self) { routine in
                    RoutineEditorView(routine: routine)
                }
                .navigationDestination(for: Workout.self) { workout in
                    WorkoutDetailView(workout: workout)
                }
            }
        }
        .listDetailColumns($columnVisibility)
        .onChange(of: selectionID) { detailPath = NavigationPath() }
        // Setup can end on the new program's page.
        .onChange(of: router.programToOpen, initial: true) { _, id in
            guard let id else { return }
            selectionID = id.uuidString
            router.programToOpen = nil
        }
        .onChange(of: programs.count) {
            // The open program was deleted: go back to the list.
            if selection.wrappedValue != nil, selectedProgram == nil { selectionID = nil }
        }
        .sheet(isPresented: $creating) {
            NextProgramSheet(current: activePrograms.first)
        }
    }
}

struct ProgramListView: View {
    @Binding var selection: UUID?

    @Query(sort: \Program.startedAt, order: .reverse) private var programs: [Program]
    @Environment(\.modelContext) private var context
    @State private var pendingDelete: Program?

    var body: some View {
        let current = programs.filter(\.isActive)
        let past = programs.filter { !$0.isActive }

        List(selection: $selection) {
            if !current.isEmpty {
                Section("Current") {
                    ForEach(current) { row(for: $0) }
                }
            }
            if !past.isEmpty {
                Section("Past") {
                    ForEach(past) { row(for: $0) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Programs")
        .overlay {
            if programs.isEmpty {
                ContentUnavailableView(
                    "No programs yet",
                    systemImage: "square.stack.3d.up",
                    description: Text("Tap + to start your first program.")
                )
            }
        }
        .programDeletionDialog($pendingDelete)
    }

    private func row(for program: Program) -> some View {
        NavigationLink(value: program.uuid) {
            VStack(alignment: .leading, spacing: 4) {
                Text(program.name)
                    .font(.headline)
                Text(ProgramDetailView.dateRange(of: program))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                Text([
                    counted(program.sortedRoutines.count, "day"),
                    counted(program.weekCount, "week"),
                    counted(program.finishedWorkouts.count, "workout"),
                ].joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Theme.tertiaryText)
                if program.isActive, let phase = program.currentPhase {
                    Text("\(phase.name) phase · week \(program.currentPhaseWeek)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(selection == program.uuid ? Theme.raised : Theme.card)
        .swipeActions {
            Button("Delete", role: .destructive) { pendingDelete = program }
                .tint(.red)
        }
    }
}

// MARK: - Program details

struct ProgramDetailView: View {
    let program: Program

    @State private var editing = false
    @State private var pendingDelete: Program?
    @Environment(\.dismiss) private var dismiss

    static func dateRange(of program: Program) -> String {
        let start = program.startedAt.formatted(.dateTime.month(.abbreviated).day().year())
        guard let end = program.endedAt else { return "Since \(start)" }
        return "\(start) to \(end.formatted(.dateTime.month(.abbreviated).day().year()))"
    }

    var body: some View {
        // The page can render once more while closing after its program was deleted.
        if program.isDeleted || program.modelContext == nil {
            Color.clear
        } else {
            // A separate view, as adding up the program's history is too slow to repeat for the form.
            ProgramDetailList(program: program)
                .equatable()
                .navigationTitle(program.name)
                .toolbar {
                    // Symbols and titles, so the actions can join a vertical bar on iPhone Duo.
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("Edit program", systemImage: "pencil") { editing = true }
                        Button("Delete program", systemImage: "trash", role: .destructive) { pendingDelete = program }
                    }
                }
                .sheet(isPresented: $editing) {
                    ProgramFormSheet(program: program)
                }
                .programDeletionDialog($pendingDelete) { dismiss() }
        }
    }
}

private struct ProgramDetailList: View, Equatable {
    let program: Program

    @Environment(AppSettings.self) private var settings
    @Query(sort: \Program.startedAt) private var programs: [Program]
    @State private var newRoutine: Routine?
    @State private var routineToDelete: Routine?
    @Environment(\.modelContext) private var context

    private var previous: Program? {
        programs.last { $0.startedAt < program.startedAt && $0 !== program }
    }

    /// Without this the query makes SwiftUI redraw the list whenever the page around it updates.
    /// Changes to the data still redraw it.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.program === rhs.program
    }

    var body: some View {
        let stats = ProgramStats(program: program)
        let previousStats = previous.map(ProgramStats.init)

        List {
            Group {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ProgramDetailView.dateRange(of: program))
                    Text(program.isActive
                        ? "Week \(program.currentWeek) of \(program.plannedWeeks)"
                        : "\(program.weekCount) weeks, planned \(program.plannedWeeks)")
                    if program.isActive, let phase = program.currentPhase {
                        Text("\(phase.name) phase, week \(program.currentPhaseWeek) of \(program.phaseWeeks)")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    StatTile(title: "Workouts", value: "\(stats.workouts.count)")
                    StatTile(title: "Per week", value: stats.workoutsPerWeek.formatted(.number.precision(.fractionLength(0...1))))
                    StatTile(title: "Sets", value: "\(stats.totalSets)")
                }
            }
            .cardRow()

            daysSection

            Group {

                if !stats.phaseRuns.isEmpty || !program.sortedSteps.isEmpty {
                    phasesCard(stats.phaseRuns)
                }

                if !stats.setsPerWeek.isEmpty {
                    muscleCard(stats: stats, previous: previousStats)
                }

                if !stats.lifts.isEmpty {
                    liftsCard(stats.lifts)
                }

                if !stats.workouts.isEmpty {
                    Text("Workouts")
                        .font(.title3.bold())
                        .padding(.top, 8)
                }
            }
            .cardRow()

            if !stats.workouts.isEmpty {
                    ForEach(stats.workouts.reversed()) { workout in
                        CardLink(value: workout) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(workout.name)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text(workout.startedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.secondaryText)
                                }
                                Spacer()
                                Text("\(workout.doneSets.count) sets")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(Theme.secondaryText)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                            .padding(16)
                            .card(radius: 20)
                        }
                        .cardRow(top: 4, bottom: 4)
                    }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .background(Theme.background)
        .navigationDestination(item: $newRoutine) { routine in
            RoutineEditorView(routine: routine)
        }
        .confirmationDialog(
            "Delete \(routineToDelete?.name ?? "day")?",
            isPresented: Binding(get: { routineToDelete != nil }, set: { if !$0 { routineToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete day", role: .destructive) {
                if let routineToDelete { deleteRoutine(routineToDelete) }
            }
        } message: {
            Text("Workouts already logged for this day stay in History.")
        }
    }

    private func muscleCard(stats: ProgramStats, previous: ProgramStats?) -> some View {
        let maxValue = stats.setsPerWeek.map(\.1).max() ?? 1
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Weekly sets by muscle")
                    .font(.headline)
                Spacer()
                if let previous = self.previous {
                    Text("vs \(previous.name)")
                        .font(.caption)
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                }
            }
            ForEach(stats.setsPerWeek, id: \.0) { muscle, value in
                HStack(spacing: 10) {
                    Text(muscle.title)
                        .font(.subheadline)
                        .frame(width: 78, alignment: .leading)
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: max(proxy.size.width * value / maxValue, 4))
                    }
                    .frame(height: 8)
                    Text(value.formatted(.number.precision(.fractionLength(1))))
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .frame(width: 40, alignment: .trailing)
                    if let previous {
                        let delta = value - (previous.setsPerWeekByMuscle[muscle] ?? 0)
                        Text(delta.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(delta >= 0 ? Theme.accentMuted : Color.red.opacity(0.8))
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }
        }
        .padding(20)
        .card(radius: 24)
    }

    private func phasesCard(_ runs: [ProgramStats.PhaseRun]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Phases")
                .font(.headline)

            let steps = program.sortedSteps
            if !steps.isEmpty {
                ForEach(Array(steps.enumerated()), id: \.element.persistentModelID) { index, step in
                    let isCurrent = program.isActive && index == program.currentStepIndex
                    let isDone = program.currentStepIndex.map { index < $0 } ?? false
                    HStack(spacing: 10) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : isCurrent ? "largecircle.fill.circle" : "circle")
                            .font(.subheadline)
                            .foregroundStyle(isDone || isCurrent ? Theme.accent : Theme.tertiaryText)
                        Text(step.phase?.name ?? "Phase")
                            .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                        Spacer()
                        Text(isCurrent ? "Week \(program.currentPhaseWeek) of \(step.weeks)" : counted(step.weeks, "week"))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(isCurrent ? Theme.accent : Theme.secondaryText)
                    }
                }
                if !runs.isEmpty {
                    Divider().overlay(Theme.separator)
                    Text("Logged")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.tertiaryText)
                }
            }

            ForEach(runs) { run in
                HStack {
                    Circle()
                        .fill(run.isCurrent ? Theme.accent : Theme.secondaryText)
                        .frame(width: 8, height: 8)
                    Text(run.name)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(run.start.formatted(.dateTime.month(.abbreviated).day())) to \(run.end.formatted(.dateTime.month(.abbreviated).day())) · \(run.workouts) workouts")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func liftsCard(_ lifts: [ProgramStats.Lift]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Estimated 1RM, start to end")
                .font(.headline)
            ForEach(lifts) { lift in
                HStack {
                    Text(lift.name)
                        .font(.subheadline)
                        .lineLimit(1)
                    Spacer()
                    Text("\(settings.display(lift.start).formatted(.number.precision(.fractionLength(0...1)))) → \(settings.estimate(lift.end))")
                        .font(.subheadline.monospacedDigit())
                    Text(lift.change.formatted(.percent.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false))))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(lift.change >= 0 ? Theme.accent : Color.red.opacity(0.8))
                        .frame(width: 56, alignment: .trailing)
                }
            }
        }
        .padding(20)
        .card(radius: 24)
    }

    /// Each day of the program with its exercises and the sets and reps of the program's phase.
    @ViewBuilder
    private var daysSection: some View {
        let phase = program.currentPhase
        HStack(alignment: .firstTextBaseline) {
            Text("Days")
                .font(.title3.bold())
            Spacer()
            if let phase {
                Text("\(phase.name) targets")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
        .padding(.top, 8)
        .cardRow()

        if program.sortedRoutines.isEmpty {
            Text("Add a day for each workout of your split, like Chest, Back and Legs.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .cardRow()
        }

        let routines = program.sortedRoutines
        ForEach(Array(routines.enumerated()), id: \.element.persistentModelID) { index, routine in
            CardLink(value: routine) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Day \(index + 1)")
                            .font(.caption.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(Theme.tertiaryText)
                        Text(routine.displayName)
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        // Room for the actions menu laid over the card.
                        Color.clear.frame(width: 32, height: 28)
                    }
                    ForEach(SetGroups.runs(routine.sortedItems), id: \.first?.persistentModelID) { run in
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(run.count > 1 ? Theme.accent : Color.clear)
                                .frame(width: 3)
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(run) { item in
                                    let targets = item.targets(for: phase)
                                    HStack {
                                        Text(item.exercise?.name ?? "Exercise")
                                            .font(.subheadline)
                                            .foregroundStyle(Color(white: 0.85))
                                        Spacer()
                                        Text("\(targets.sets) × \(targets.reps)")
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(item.override(for: phase) == nil ? Theme.secondaryText : Theme.accentMuted)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(18)
                .card(radius: 22)
            }
            .overlay(alignment: .topTrailing) {
                Menu {
                    dayActions(routine, index: index, in: routines)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(Theme.raised, in: Circle())
                }
                .accessibilityLabel("Day actions")
                .padding(12)
            }
            .contextMenu {
                dayActions(routine, index: index, in: routines)
            }
            // Not a full swipe: deleting asks for confirmation first.
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Delete", systemImage: "trash") { routineToDelete = routine }
                    .tint(.red)
            }
            .swipeActions(edge: .leading) {
                Button("Duplicate", systemImage: "plus.square.on.square") {
                    ProgramBuilder.copy(routine, into: program, name: "\(routine.displayName) copy", in: context)
                }
                .tint(Theme.raised)
            }
            .cardRow()
        }

        Button(action: addDay) {
            Label("Add day", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Theme.accent.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                )
        }
        .buttonStyle(.plain)
        .cardRow()
    }

    @ViewBuilder
    private func dayActions(_ routine: Routine, index: Int, in routines: [Routine]) -> some View {
        Button("Move earlier", systemImage: "arrow.up") { move(routine, by: -1, in: routines) }
            .disabled(index == 0)
        Button("Move later", systemImage: "arrow.down") { move(routine, by: 1, in: routines) }
            .disabled(index == routines.count - 1)
        Button("Duplicate", systemImage: "plus.square.on.square") {
            ProgramBuilder.copy(routine, into: program, name: "\(routine.displayName) copy", in: context)
        }
        Divider()
        Button("Delete day", systemImage: "trash", role: .destructive) { routineToDelete = routine }
    }

    private func addDay() {
        let routine = Routine(name: "")
        context.insert(routine)
        routine.order = (program.sortedRoutines.map(\.order).max() ?? -1) + 1
        routine.program = program
        newRoutine = routine
    }

    private func move(_ routine: Routine, by offset: Int, in routines: [Routine]) {
        var ordered = routines
        guard let index = ordered.firstIndex(where: { $0 === routine }), ordered.indices.contains(index + offset) else { return }
        ordered.swapAt(index, index + offset)
        for (order, item) in ordered.enumerated() { item.order = order }
    }

    private func deleteRoutine(_ routine: Routine) {
        let remaining = program.sortedRoutines.filter { $0 !== routine }
        context.delete(routine)
        for (order, item) in remaining.enumerated() { item.order = order }
        try? context.save()
    }
}

/// Aggregates for one program, used for its summary and for comparing it with the previous program.
struct ProgramStats {
    struct Lift: Identifiable {
        let name: String
        let start: Double
        let end: Double
        let sessions: Int
        var id: String { name }
        var change: Double { start > 0 ? end / start - 1 : 0 }
    }

    struct PhaseRun: Identifiable {
        let name: String
        let start: Date
        let end: Date
        let workouts: Int
        let isCurrent: Bool
        var id: Date { start }
    }

    let workouts: [Workout]
    let weeks: Int
    let phaseRuns: [PhaseRun]
    let totalSets: Int
    let setsPerWeekByMuscle: [MuscleGroup: Double]
    let lifts: [Lift]

    init(program: Program) {
        workouts = program.finishedWorkouts
        weeks = program.weekCount

        // Consecutive workouts in the same phase form one run.
        var runs: [PhaseRun] = []
        for workout in workouts {
            let name = workout.phaseName ?? "No phase"
            if let last = runs.last, last.name == name {
                runs[runs.count - 1] = PhaseRun(name: name, start: last.start, end: workout.startedAt, workouts: last.workouts + 1, isCurrent: false)
            } else {
                runs.append(PhaseRun(name: name, start: workout.startedAt, end: workout.startedAt, workouts: 1, isCurrent: false))
            }
        }
        if program.isActive, let last = runs.last, last.name == program.currentPhase?.name {
            runs[runs.count - 1] = PhaseRun(name: last.name, start: last.start, end: last.end, workouts: last.workouts, isCurrent: true)
        }
        phaseRuns = runs

        var setsByMuscle: [MuscleGroup: Int] = [:]
        var sessionsByExercise: [String: [(Date, Double)]] = [:]
        var total = 0
        for workout in workouts {
            for entry in workout.sortedEntries {
                let done = entry.doneSets
                total += done.count
                guard let exercise = entry.exercise else { continue }
                setsByMuscle[exercise.muscle, default: 0] += done.count
                if exercise.isWeighted, entry.bestE1RM > 0 {
                    sessionsByExercise[exercise.name, default: []].append((workout.startedAt, entry.bestE1RM))
                }
            }
        }
        totalSets = total
        let weekCount = Double(max(weeks, 1))
        setsPerWeekByMuscle = setsByMuscle.mapValues { Double($0) / weekCount }
        lifts = sessionsByExercise
            .compactMap { name, sessions -> Lift? in
                let ordered = sessions.sorted { $0.0 < $1.0 }
                guard ordered.count >= 2, let first = ordered.first, let last = ordered.last else { return nil }
                return Lift(name: name, start: first.1, end: last.1, sessions: ordered.count)
            }
            .sorted { ($0.sessions, $0.end) > ($1.sessions, $1.end) }
            .prefix(8)
            .map { $0 }
    }

    var workoutsPerWeek: Double {
        Double(workouts.count) / Double(max(weeks, 1))
    }

    /// Muscle groups with work in this program, most trained first.
    var setsPerWeek: [(MuscleGroup, Double)] {
        setsPerWeekByMuscle.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }
}

// MARK: - Deleting

extension View {
    /// Confirms deleting a program, offering to keep its workouts in History or delete them too.
    func programDeletionDialog(_ program: Binding<Program?>, onDeleted: @escaping () -> Void = {}) -> some View {
        modifier(ProgramDeletionDialog(program: program, onDeleted: onDeleted))
    }
}

private struct ProgramDeletionDialog: ViewModifier {
    @Binding var program: Program?
    let onDeleted: () -> Void

    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Delete \(program?.name ?? "program")?",
            isPresented: Binding(get: { program != nil }, set: { if !$0 { program = nil } }),
            titleVisibility: .visible
        ) {
            if let program {
                let workouts = program.finishedWorkouts.count
                Button(workouts > 0 ? "Delete program, keep workouts" : "Delete program", role: .destructive) {
                    delete(program, includingWorkouts: false)
                }
                if workouts > 0 {
                    Button("Delete program and \(workouts) workout\(workouts == 1 ? "" : "s")", role: .destructive) {
                        delete(program, includingWorkouts: true)
                    }
                }
            }
        } message: {
            if let program {
                Text(program.isActive
                    ? "This is your current program. Its days are deleted and you can start a new program from the Train tab."
                    : "Its days are deleted. Workouts you keep stay in History without a program.")
            }
        }
    }

    private func delete(_ program: Program, includingWorkouts: Bool) {
        if includingWorkouts {
            // A workout in progress is never deleted here; it only loses its link to the program.
            for workout in program.finishedWorkouts {
                context.delete(workout)
            }
        }
        self.program = nil
        context.delete(program)
        try? context.save()
        onDeleted()
    }
}

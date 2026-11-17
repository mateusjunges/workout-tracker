import SwiftData
import SwiftUI

struct TrainView: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt)
    private var activeWorkouts: [Workout]

    @State private var path = NavigationPath()
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let workout = activeWorkouts.first {
                    ActiveWorkoutView(workout: workout)
                } else {
                    StartWorkoutView(path: $path)
                }
            }
            .background(Theme.background)
            .navigationDestination(for: Routine.self) { routine in
                RoutineEditorView(routine: routine)
            }
            .navigationDestination(for: Program.self) { program in
                ProgramDetailView(program: program)
            }
            .navigationDestination(for: Workout.self) { workout in
                WorkoutDetailView(workout: workout)
            }
        }
        // Setup can end on a new day, opened here so going back lands on the day ready to start.
        .onChange(of: router.routineToEdit, initial: true) { _, id in
            guard let id else { return }
            router.routineToEdit = nil
            let descriptor = FetchDescriptor<Routine>(predicate: #Predicate { $0.uuid == id })
            if let routine = try? context.fetch(descriptor).first {
                path = NavigationPath()
                path.append(routine)
            }
        }
    }
}

struct StartWorkoutView: View {
    @Binding var path: NavigationPath

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Program> { $0.endedAt == nil }, sort: \Program.startedAt, order: .reverse)
    private var activePrograms: [Program]

    @State private var showingNextProgram = false
    @State private var editingProgram: Program?
    @State private var switchingPhase: Program?

    private var program: Program? { activePrograms.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(.app)))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.secondaryText)
                    Text("Train")
                        .font(.largeTitle.bold())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)

                if let program {
                    ProgramCard(
                        program: program,
                        onOpen: { path.append(program) },
                        onEdit: { editingProgram = program },
                        onSwitchPhase: { switchingPhase = program },
                        onNextProgram: { showingNextProgram = true }
                    )
                    routines(of: program)
                } else {
                    noProgramCard
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingNextProgram) {
            NextProgramSheet(current: program)
        }
        .sheet(item: $editingProgram) { program in
            ProgramFormSheet(program: program)
        }
        .sheet(item: $switchingPhase) { program in
            PhasePickerSheet(program: program)
        }
    }

    /// The program's days, ready to start. Days are created and organized on the program page.
    private func routines(of program: Program) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            daysHeader(for: program)

            if program.sortedRoutines.isEmpty {
                emptyDays(for: program)
            }

            let next = program.nextRoutine
            AdaptiveColumns(items: program.sortedRoutines.enumerated().map(NumberedRoutine.init)) { day in
                RoutineCard(routine: day.routine, day: day.number, phase: program.currentPhase, isNext: day.routine === next) {
                    WorkoutBuilder.start(routine: day.routine, in: context)
                } onEdit: {
                    path.append(day.routine)
                }
            }
        }
    }

    private func daysHeader(for program: Program) -> some View {
        HStack {
            Text("Days")
                .font(.title2.bold())
            Spacer()
            Button {
                path.append(program)
            } label: {
                Text("Edit")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.raised, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func emptyDays(for program: Program) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("This program has no days yet. Add one for each workout of your split on the program page.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Button("Open program") { path.append(program) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Theme.accent, in: Capsule())
                .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .card()
    }

    private var noProgramCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No active program")
                .font(.title3.weight(.semibold))
            Text("A program groups the routines you follow for a few months. Start one to plan your workouts.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Button("Start a program") { showingNextProgram = true }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(.black)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

private struct ProgramCard: View {
    /// The card's two halves, one on each side of a fold when it has room for two columns.
    private enum Part: Identifiable, CaseIterable {
        case summary, phase
        var id: Self { self }
    }

    let program: Program
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onSwitchPhase: () -> Void
    let onNextProgram: () -> Void

    var body: some View {
        AdaptiveColumns(items: Part.allCases, spacing: 14) { part in
            switch part {
            case .summary: summary
            case .phase: phase
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }

    private var week: Int { program.currentWeek }
    private var planned: Int { max(program.plannedWeeks, 1) }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    (program.name.isEmpty ? Text("Current program") : Text(program.displayName))
                        .font(.title3.weight(.semibold))
                    Text("Week \(week) of \(planned) · since \(program.startedAt, format: .dateTime.month(.abbreviated).day())")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Menu {
                    Button("Program details", systemImage: "chart.bar.xaxis", action: onOpen)
                    Button("Switch phase", systemImage: "arrow.triangle.swap", action: onSwitchPhase)
                    Button("Edit program", systemImage: "pencil", action: onEdit)
                    Button("Start next program", systemImage: "arrow.forward.circle", action: onNextProgram)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 36, height: 36)
                        .background(Theme.raised, in: Circle())
                }
                .accessibilityLabel("Program actions")
            }

            ProgressView(value: min(Double(week) / Double(planned), 1))
                .tint(Theme.accent)
        }
    }

    private var phase: some View {
        let phaseWeek = program.currentPhaseWeek

        return VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 12) {
                Button(action: onSwitchPhase) {
                    HStack(spacing: 10) {
                        Image(systemName: "dial.medium")
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            (program.currentPhase.map { Text("\($0.displayName) phase · \($0.scheme)") } ?? Text("No phase selected"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Text(phaseDetail(week: phaseWeek))
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if program.currentPhase == nil {
                    actionButton("Choose a phase", action: onSwitchPhase)
                } else if phaseWeek > program.currentPhaseLength {
                    if let next = program.nextStep, let phase = next.phase {
                        // One tap to move on to the next step of the plan.
                        actionButton("Start \(phase.displayName) · \(phase.scheme)") {
                            program.startStep(at: (program.currentStepIndex ?? -1) + 1)
                        }
                    } else {
                        actionButton("Time to switch phase", action: onSwitchPhase)
                    }
                }
            }
            .padding(12)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if week >= planned {
                HStack(spacing: 12) {
                    Image(systemName: "flag.checkered")
                        .foregroundStyle(Theme.accent)
                    (week > planned ? Text("Past the planned \(planned) weeks") : Text("Last planned week"))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Button("Plan next", action: onNextProgram)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.accent, in: Capsule())
                        .buttonStyle(.plain)
                }
                .padding(12)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private func phaseDetail(week: Int) -> String {
        guard program.currentPhase != nil else {
            return String(localized: "Choose the rep scheme you are following", bundle: .app, locale: .app)
        }
        let length = program.currentPhaseLength
        if let next = program.nextStep?.phase {
            return String(localized: "Week \(week) of \(length) · Next: \(next.displayName)", bundle: .app, locale: .app)
        }
        return String(localized: "Week \(week) of \(length)", bundle: .app, locale: .app)
    }

    private func actionButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A day of the program with its position in the split, for the day cards.
private struct NumberedRoutine: Identifiable {
    let number: Int
    let routine: Routine
    var id: PersistentIdentifier { routine.persistentModelID }

    init(_ element: (offset: Int, element: Routine)) {
        number = element.offset + 1
        routine = element.element
    }
}

private struct RoutineCard: View {
    let routine: Routine
    let day: Int
    let phase: Phase?
    let isNext: Bool
    let onStart: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    (isNext
                        ? Text("\(Text("Day \(day) · ").foregroundStyle(Theme.tertiaryText))\(Text("Up next").foregroundStyle(Theme.accent))")
                        : Text("Day \(day)").foregroundStyle(Theme.tertiaryText))
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                    Text(routine.displayName)
                        .font(.title3.weight(.semibold))
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Button(action: onStart) {
                    Text("Start")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                // A day without exercises has nothing to start; tapping the card opens it to add some.
                .disabled(routine.sortedItems.isEmpty)
                .opacity(routine.sortedItems.isEmpty ? 0.35 : 1)
            }

            if !routine.sortedItems.isEmpty {
                Text(SetGroups.runs(routine.sortedItems).map { run in
                    run.map { item in
                        let targets = item.targets(for: phase)
                        let name = item.exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app)
                        return "\(targets.sets)×\(targets.reps)  \(name)"
                    }.joined(separator: run.count > 1 ? "  +  " : "")
                }.joined(separator: "\n"))
                .font(.subheadline)
                .foregroundStyle(Theme.tertiaryText)
                .lineSpacing(3)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
        .overlay {
            if isNext {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Theme.accent.opacity(0.6), lineWidth: 1.5)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }

    private var subtitle: String {
        let count = routine.sortedItems.count
        var text = counted(count, .exercises)
        if let last = routine.lastUsedAt {
            text += " · \(last.formatted(.relative(presentation: .named).locale(.app)))"
        }
        return text
    }
}

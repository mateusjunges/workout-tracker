import SwiftData
import SwiftUI
import UserNotifications

/// The first-run setup: what the app is about, the equipment the user owns, how often they train
/// and how, then a program to start with and a first workout ready to log. Every step can be
/// skipped, which closes the setup and keeps whatever was already chosen.
struct OnboardingView: View {
    let mode: OnboardingMode

    enum Step: Int, CaseIterable, Comparable {
        case welcome, equipment, days, phase, program, permissions, ready

        static func < (lhs: Step, rhs: Step) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private enum Exit {
        /// Close and stay where the app was.
        case stay
        case train
        case workout(Routine)
        /// A new, empty day of the program, opened in the day editor.
        case newDay(Program)
    }

    private enum NotificationState {
        case unknown, off, allowed, denied
    }

    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: \Phase.order) private var phases: [Phase]
    @Query(filter: #Predicate<Program> { $0.endedAt == nil }, sort: \Program.startedAt, order: .reverse)
    private var activePrograms: [Program]

    @State private var step = Step.welcome
    @State private var movingForward = true
    @State private var didLoadDefaults = false
    @State private var daysPerWeek = 3
    @State private var selectedPhase: Phase?
    @State private var usesCustomPhase = false
    @State private var customName = ""
    @State private var customSets = 3
    @State private var customReps = 12
    @State private var selectedProgram: ProgramChoice?
    @State private var applied: AppliedSetup?
    /// The program running when a replay opened, which the user can keep.
    @State private var originalProgram: Program?
    @State private var notifications = NotificationState.unknown
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                page
                    .id(step)
                    .transition(pageTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .tint(Theme.accent)
        .onAppear(perform: loadDefaults)
        .onChange(of: step) {
            // Moves VoiceOver to the new page's title once the transition has settled.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                titleFocused = true
            }
        }
    }

    // MARK: Navigation

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private func go(to next: Step) {
        movingForward = next > step
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.35)) {
            step = next
        }
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) { go(to: next) }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            if step > .welcome {
                Button {
                    if let previous = Step(rawValue: step.rawValue - 1) { go(to: previous) }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Theme.raised, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }
            StepProgress(current: step.rawValue, total: Step.allCases.count)
            Spacer(minLength: 8)
            if step < .ready {
                Button("Skip") { finish(.stay) }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(minHeight: 44)
                    .accessibilityHint("Closes setup. You can replay it from Settings.")
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome: welcomePage
        case .equipment: equipmentPage
        case .days: daysPage
        case .phase: phasePage
        case .program: programPage
        case .permissions: permissionsPage
        case .ready: readyPage
        }
    }

    // MARK: Welcome

    private var welcomePage: some View {
        OnboardingPage(
            title: Text("Train on a weekly split"),
            subtitle: Text("Every session is planned, so you open the app and start lifting."),
            symbol: "dumbbell.fill",
            titleFocus: $titleFocused
        ) {
            FeatureRow(
                symbol: "square.stack.3d.up.fill",
                title: Text("Programs"),
                text: Text("Your week of training days. Every few months, copy it forward and swap what changes.")
            )
            FeatureRow(
                symbol: "dial.medium",
                title: Text("Phases set your reps"),
                text: Text("Strength, Hypertrophy or Endurance sets the sets and reps for every exercise.")
            )
            FeatureRow(
                symbol: "scalemass.fill",
                title: Text("Weights follow the phase"),
                text: Text("Filled in from the last time in the same phase, or estimated and rounded to the plates you own.")
            )
            Label("No account needed. Your data stays in your iCloud.", systemImage: "lock.icloud")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
                .padding(.top, 4)
        } actions: {
            Button(action: advance) {
                mode == .firstRun ? Text("Get started") : Text("Continue")
            }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    // MARK: Equipment

    private var equipmentPage: some View {
        @Bindable var settings = settings

        return OnboardingPage(
            title: Text("Your equipment"),
            subtitle: Text("Weights round to loads you can set up with what you own."),
            titleFocus: $titleFocused
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Units")
                    .font(.headline)
                Picker("Weight unit", selection: $settings.unit) {
                    ForEach(WeightUnit.allCases) { unit in
                        Text(unit.rawValue)
                            .accessibilityLabel(unit == .kg ? Text("Kilograms") : Text("Pounds"))
                            .tag(unit)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(18)
            .card(radius: 22)

            VStack(spacing: 0) {
                HStack {
                    Text("Bar")
                        .font(.headline)
                    Spacer()
                    Picker("Bar weight", selection: $settings.barWeight) {
                        ForEach(settings.unit.barOptions, id: \.self) { bar in
                            Text("\(settings.number(bar)) \(settings.unit.rawValue)").tag(bar)
                        }
                    }
                }
                .padding(.vertical, 12)
                Divider()
                    .overlay(Theme.separator)
                HStack {
                    Text("Dumbbell and machine step")
                        .font(.headline)
                    Spacer()
                    Picker("Dumbbell and machine step", selection: $settings.weightStep) {
                        ForEach(settings.unit.stepOptions, id: \.self) { step in
                            Text("\(settings.number(step)) \(settings.unit.rawValue)").tag(step)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .tint(Theme.accent)
            .padding(.horizontal, 18)
            .padding(.vertical, 2)
            .card(radius: 22)

            VStack(alignment: .leading, spacing: 12) {
                Text("Plates you own")
                    .font(.headline)
                PlateGrid()
                Text("Tap a plate to add or remove it. Barbell weights go up by your smallest pair.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(18)
            .card(radius: 22)
        } actions: {
            Button("Continue", action: advance)
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    // MARK: Days

    private var daysPage: some View {
        OnboardingPage(
            title: Text("How many days a week do you train?"),
            subtitle: Text("Days rotate in order, so a missed day simply moves to your next session."),
            titleFocus: $titleFocused
        ) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], spacing: 10) {
                ForEach(Array(ProgramTemplate.dayCounts), id: \.self) { count in
                    let isSelected = count == daysPerWeek
                    Button {
                        daysPerWeek = count
                        selectedProgram = nil
                    } label: {
                        VStack(spacing: 2) {
                            Text(count, format: .number)
                                .font(.title.bold().monospacedDigit())
                            Text("days")
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(isSelected ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .background(isSelected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(count) days a week"))
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Splits that fit")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                ForEach(ProgramTemplate.options(forDaysPerWeek: daysPerWeek)) { template in
                    Label(template.title, systemImage: "checkmark")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .card(radius: 22)
            .accessibilityElement(children: .combine)
        } actions: {
            Button("Continue", action: advance)
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    // MARK: Phase

    private var phasePage: some View {
        OnboardingPage(
            title: Text("Pick a starting phase"),
            subtitle: Text("A phase sets the sets and reps for every exercise. After a few weeks you switch, and your weights follow."),
            titleFocus: $titleFocused
        ) {
            ForEach(phases) { phase in
                ChoiceCard(
                    title: Text(phase.displayName),
                    subtitle: Text(description(of: phase)),
                    value: Text(phase.scheme).accessibilityLabel(Text(verbatim: setsAndReps(phase.sets, phase.reps))),
                    badge: mode == .firstRun && phase.seedKey == "hypertrophy" ? Text("Good first phase") : nil,
                    isSelected: !usesCustomPhase && phase === effectivePhase
                ) {
                    usesCustomPhase = false
                    selectedPhase = phase
                }
            }
            ChoiceCard(
                title: Text("Custom"),
                subtitle: Text("Your own sets and reps."),
                value: usesCustomPhase
                    ? Text(verbatim: "\(customSets) × \(customReps)").accessibilityLabel(Text(verbatim: setsAndReps(customSets, customReps)))
                    : nil,
                isSelected: usesCustomPhase
            ) {
                usesCustomPhase = true
            } expanded: {
                VStack(spacing: 12) {
                    TextField("Name", text: $customName, prompt: Text("Custom"))
                        .textInputAutocapitalization(.words)
                        .padding(12)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Stepper("\(customSets) sets", value: $customSets, in: 1...10)
                    Stepper("\(customReps) reps", value: $customReps, in: 1...50)
                }
            }
        } actions: {
            Button("Continue", action: advance)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(phaseChoice == nil)
        }
    }

    private func description(of phase: Phase) -> String {
        switch phase.seedKey {
        case "strength": String(localized: "Heavier weights, fewer reps.", bundle: .app, locale: .app)
        case "hypertrophy": String(localized: "Moderate weights to build muscle.", bundle: .app, locale: .app)
        case "endurance": String(localized: "Lighter weights, many reps.", bundle: .app, locale: .app)
        default: setsAndReps(phase.sets, phase.reps)
        }
    }

    /// "3 sets × 12 reps", each count with its own plural form.
    private func setsAndReps(_ sets: Int, _ reps: Int) -> String {
        let repsText = String(localized: "\(reps) reps", bundle: .app, locale: .app)
        return "\(counted(sets, .sets)) × \(repsText)"
    }

    private var effectivePhase: Phase? {
        selectedPhase ?? phases.first { $0.seedKey == "hypertrophy" } ?? phases.first
    }

    private var phaseChoice: PhaseChoice? {
        if usesCustomPhase {
            return .custom(name: customName, sets: customSets, reps: customReps)
        }
        return effectivePhase.map(PhaseChoice.existing)
    }

    // MARK: Program

    private var currentProgram: Program? { activePrograms.first }

    /// Replaying the setup can keep the program already running; a new install has only the sample.
    private var offersKeep: Bool {
        mode == .replay && originalProgram.map { !$0.isDeleted } == true
    }

    private var templates: [ProgramTemplate] {
        ProgramTemplate.options(forDaysPerWeek: daysPerWeek)
    }

    private var programChoice: ProgramChoice {
        if let selectedProgram, selectedProgram != .keepCurrent || offersKeep {
            return selectedProgram
        }
        if offersKeep { return .keepCurrent }
        return templates.first.map(ProgramChoice.template) ?? .scratch
    }

    private var programPage: some View {
        OnboardingPage(
            title: Text("Choose your program"),
            subtitle: Text("Made for \(daysPerWeek) days a week. You can swap any exercise later."),
            titleFocus: $titleFocused
        ) {
            if offersKeep, let originalProgram {
                ChoiceCard(
                    title: Text("Keep \(originalProgram.displayName)"),
                    subtitle: Text("Stay on your current days and exercises."),
                    detail: Text(verbatim: originalProgram.sortedRoutines.map(\.displayName).joined(separator: " · ")),
                    isSelected: programChoice == .keepCurrent
                ) { selectedProgram = .keepCurrent }
            }
            ForEach(templates) { template in
                let days = template.days(forDaysPerWeek: daysPerWeek)
                ChoiceCard(
                    title: Text(template.title),
                    subtitle: Text(template.summary),
                    detail: Text(verbatim: days.map { BuiltInName.localized($0.name) }.joined(separator: " · ")),
                    isSelected: programChoice == .template(template)
                ) { selectedProgram = .template(template) }
            }
            ChoiceCard(
                title: Text("Start from scratch"),
                subtitle: Text("An empty program. Add your own days and exercises."),
                isSelected: programChoice == .scratch
            ) { selectedProgram = .scratch }

            if offersKeep, programChoice != .keepCurrent {
                Label("Your current program moves to past programs, with all its history.", systemImage: "archivebox")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.top, 4)
            }
        } actions: {
            Button(action: createProgram) {
                programChoice == .keepCurrent ? Text("Continue") : Text("Create program")
            }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(phaseChoice == nil)
        }
    }

    private func createProgram() {
        guard let phaseChoice else { return }
        applied = OnboardingSetup.apply(
            program: programChoice,
            daysPerWeek: daysPerWeek,
            phase: phaseChoice,
            replacingStarter: mode == .firstRun,
            undoing: applied,
            in: context
        )
        // A custom phase now exists; picking it again must not create a second one.
        if let created = applied?.createdPhase {
            usesCustomPhase = false
            selectedPhase = created
        }
        advance()
    }

    // MARK: Permissions

    private var permissionsPage: some View {
        OnboardingPage(
            title: Text("Stay on track"),
            subtitle: Text("Both are optional, and you can change them later in Settings."),
            titleFocus: $titleFocused
        ) {
            FeatureRow(
                symbol: "bell.badge.fill",
                title: Text("Phase reminders"),
                text: Text("A nudge on the morning it is time to switch phase. Rest timer alerts use the same permission.")
            ) {
                notificationControl
            }
            FeatureRow(
                symbol: "heart.fill",
                title: Text("Apple Health"),
                text: Text("Workouts you track on Apple Watch are saved to Health with heart rate and calories. The watch asks for access the first time you start one.")
            ) {
                Label("Asked on Apple Watch", systemImage: "applewatch")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.secondaryText)
            }
        } actions: {
            Button("Continue", action: advance)
                .buttonStyle(PrimaryButtonStyle())
        }
        .task { await refreshNotificationState() }
    }

    @ViewBuilder
    private var notificationControl: some View {
        switch notifications {
        case .allowed:
            Label("Reminders on", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
        case .denied:
            Text("Notifications are off for Workouts. You can turn them on in the Settings app.")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
        case .unknown, .off:
            Button {
                Task { await turnOnReminders() }
            } label: {
                Text("Turn on reminders")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func refreshNotificationState() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        switch status {
        case .denied: notifications = .denied
        case .authorized, .provisional, .ephemeral: notifications = settings.phaseReminders ? .allowed : .off
        default: notifications = .off
        }
    }

    private func turnOnReminders() async {
        let granted = await PhaseReminder.requestPermission()
        settings.phaseReminders = granted
        notifications = granted ? .allowed : .denied
    }

    // MARK: Ready

    private var readyProgram: Program? {
        applied?.program ?? currentProgram
    }

    /// The day to start: the first of a new program, or the next one of a kept program.
    private var firstDay: Routine? {
        guard let program = readyProgram else { return nil }
        return applied?.createdProgram == true ? program.sortedRoutines.first { !$0.sortedItems.isEmpty } : program.nextRoutine
    }

    private var readyPage: some View {
        OnboardingPage(
            title: Text("You're all set"),
            subtitle: firstDay == nil
                ? Text("Add the days of your week, then start your first workout.")
                : Text("Your first workout is ready to log."),
            symbol: "checkmark",
            titleFocus: $titleFocused
        ) {
            if let day = firstDay {
                dayPreview(day)
                Label("This first time, set the weight on each set. Next time it fills in from this session.", systemImage: "scalemass")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.top, 4)
            } else if let program = readyProgram {
                VStack(alignment: .leading, spacing: 6) {
                    Text(program.displayName)
                        .font(.title3.weight(.semibold))
                    if let phase = program.currentPhase {
                        Text("\(phase.displayName) phase · \(phase.scheme)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text("No days yet. Add one for each workout of your week.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .card()
                .accessibilityElement(children: .combine)
            }
        } actions: {
            if let day = firstDay {
                Button("Start \(day.displayName)") { finish(.workout(day)) }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Not now, show my program") { finish(.train) }
                    .font(.headline)
                    .foregroundStyle(Theme.accentMuted)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else if let program = readyProgram {
                Button("Add your first day") { finish(.newDay(program)) }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                Button("Done") { finish(.train) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func dayPreview(_ day: Routine) -> some View {
        let phase = readyProgram?.currentPhase
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                (applied?.createdProgram == true ? Text("Day 1") : Text("Up next"))
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.tertiaryText)
                Text(day.displayName)
                    .font(.title2.bold())
                if let phase {
                    Text("\(phase.displayName) phase · \(phase.scheme)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(day.sortedItems) { item in
                    let targets = item.targets(for: phase)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: "\(targets.sets) × \(targets.reps)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                            .frame(minWidth: 56, alignment: .leading)
                        Text(verbatim: exerciseName(item))
                            .font(.body)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(exerciseName(item)), \(setsAndReps(targets.sets, targets.reps))"))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .card()
    }

    private func exerciseName(_ item: RoutineItem) -> String {
        item.exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app)
    }

    // MARK: Finishing

    private func loadDefaults() {
        guard !didLoadDefaults else { return }
        didLoadDefaults = true
        guard mode == .replay, let program = currentProgram else { return }
        originalProgram = program
        if !program.sortedRoutines.isEmpty {
            daysPerWeek = min(max(program.sortedRoutines.count, ProgramTemplate.dayCounts.lowerBound), ProgramTemplate.dayCounts.upperBound)
        }
        selectedPhase = program.currentPhase
    }

    private func finish(_ exit: Exit) {
        AppServices.onboarding.markCompleted()
        switch exit {
        case .stay:
            break
        case .train:
            router.tab = .train
        case .workout(let routine):
            WorkoutBuilder.start(routine: routine, in: context)
            try? context.save()
            router.tab = .train
        case .newDay(let program):
            let routine = OnboardingSetup.addFirstDay(to: program, in: context)
            router.tab = .train
            router.routineToEdit = routine.uuid
        }
        router.onboarding = nil
    }
}

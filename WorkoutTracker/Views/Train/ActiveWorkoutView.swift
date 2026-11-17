import SwiftData
import SwiftUI

struct ActiveWorkoutView: View {
    @Bindable var workout: Workout

    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(RestTimer.self) private var restTimer
    @Environment(WorkoutSession.self) private var session

    @State private var editingSet: WorkoutSet?
    @State private var showingPicker = false
    @State private var showingFinish = false
    @State private var showingDiscard = false
    @State private var showingRename = false
    @State private var draftName = ""
    @State private var progressExercise: Exercise?
    /// True while the exercise pane sits beside the sets, as on the open inner display of iPhone
    /// Duo. The chips above the sets repeat the pane, so they hide meanwhile.
    @State private var paneFitsBeside = false

    private var entries: [WorkoutEntry] { workout.sortedEntries }

    private var selectedID: UUID? {
        get { session.selectedEntryID }
        nonmutating set { session.selectedEntryID = newValue }
    }

    private var selectedEntry: WorkoutEntry? {
        entries.first { $0.uuid == selectedID } ?? entries.first
    }

    var body: some View {
        arrangedContent
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: restTimer.completions)
        .task { if settings.autoStartRest { RestTimer.requestPermission() } }
        .onChange(of: session.liveState(for: workout), initial: true) {
            session.refreshLiveActivity()
        }
        .sheet(item: $editingSet) { set in
            loggerSheet(for: set)
        }
        .sheet(isPresented: $showingPicker) {
            ExercisePickerView { exercises in add(exercises) }
        }
        .sheet(item: $progressExercise) { exercise in
            NavigationStack {
                ExerciseProgressView(exercise: exercise)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { progressExercise = nil }
                        }
                    }
            }
        }
        .confirmationDialog(finishTitle, isPresented: $showingFinish, titleVisibility: .visible) {
            if workout.doneSets.isEmpty {
                Button("Discard workout", role: .destructive) { discard() }
            } else {
                Button("Finish workout") { session.finish(workout) }
            }
        } message: {
            Text(finishMessage)
        }
        .confirmationDialog("Discard this workout?", isPresented: $showingDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { discard() }
        } message: {
            Text("Everything logged in this workout will be deleted.")
        }
        .alert("Rename workout", isPresented: $showingRename) {
            TextField("Name", text: $draftName)
            Button("Save") {
                let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { workout.name = BuiltInName.edited(name, stored: workout.name) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// The sets, with the exercise list beside them when there is room. On iPhone Duo the
    /// arrangement puts one on each side of the fold when the phone is partly folded. Closed, or
    /// taller than wide, it shows only the sets, and the chips switch exercises.
    @ViewBuilder
    private var arrangedContent: some View {
        if #available(iOS 27.1, *) {
            ArrangementView {
                setsColumn
            } secondary: {
                ExercisePane(
                    entries: entries,
                    selectedID: selectedEntry?.uuid,
                    onSelect: { selectedID = $0.uuid },
                    onAdd: { showingPicker = true }
                )
                .splitArrangementLayoutRatio(minHorizontal: 0.3, idealHorizontal: 0.36, maxHorizontal: 0.42)
            }
            .arrangementViewStyle(.split.axes(.horizontal))
            .arrangementFitsBeside($paneFitsBeside)
        } else {
            setsColumn
        }
    }

    private var setsColumn: some View {
        ScrollView {
            VStack(spacing: 20) {
                header

                if entries.isEmpty {
                    emptyState
                } else {
                    if !paneFitsBeside {
                        exerciseChips
                    }
                    if let entry = selectedEntry {
                        EntryCard(
                            entry: entry,
                            workout: workout,
                            group: SetGroups.group(containing: entry, in: entries),
                            canMoveUp: entry.order != entries.first?.order,
                            canMoveDown: entry.order != entries.last?.order,
                            canPairWithNext: entry !== entries.last && !SetGroups.isPairedWithNext(entry, in: entries),
                            onEdit: { editingSet = $0 },
                            onShowProgress: { progressExercise = entry.exercise },
                            onMove: { move(entry, by: $0) },
                            onPairWithNext: { SetGroups.pairWithNext(entry, in: entries) },
                            onUngroup: { SetGroups.removeFromGroup(entry, in: entries) },
                            onRemove: { remove(entry) }
                        )
                        primaryAction(for: entry)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .animation(.snappy, value: selectedEntry?.uuid)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            if restTimer.isRunning {
                RestTimerBar()
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: restTimer.isRunning)
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 12) {
            Menu {
                Button("Rename", systemImage: "pencil") {
                    draftName = workout.displayName
                    showingRename = true
                }
                Button("Add exercise", systemImage: "plus") { showingPicker = true }
                Divider()
                Button("Discard workout", systemImage: "trash", role: .destructive) { showingDiscard = true }
            } label: {
                HStack(spacing: 8) {
                    Text(workout.displayName)
                        .font(.title.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.secondaryText)
                }
                .foregroundStyle(Color(white: 0.85))
            }

            Spacer(minLength: 8)

            Text(workout.startedAt, style: .timer)
                .font(.title3.monospacedDigit())
                .foregroundStyle(Color(white: 0.85))
                .padding(.horizontal, 20)
                .frame(height: 52)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().stroke(Theme.separator, lineWidth: 1))

            CircleIconButton(systemName: "checkmark", prominent: true) { showingFinish = true }
                .accessibilityLabel("Finish workout")
        }
        .padding(.top, 8)
    }

    private var exerciseChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(SetGroups.runs(entries), id: \.first?.uuid) { run in
                        if run.count > 1 {
                            HStack(spacing: 2) {
                                Image(systemName: "link")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.accent)
                                    .padding(.leading, 10)
                                    .padding(.trailing, 2)
                                ForEach(run) { entry in chip(for: entry) }
                            }
                            .background(Theme.accent.opacity(0.08), in: Capsule())
                            .overlay(Capsule().stroke(Theme.accent.opacity(0.45), lineWidth: 1))
                        } else if let entry = run.first {
                            chip(for: entry)
                        }
                    }

                    Button {
                        showingPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add exercise")
                }
                .padding(4)
            }
            .scrollIndicators(.hidden)
            .background(Theme.card, in: Capsule())
            .onChange(of: selectedID) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func chip(for entry: WorkoutEntry) -> some View {
        let isSelected = entry.uuid == selectedEntry?.uuid
        let done = entry.doneSets.count
        let total = entry.sortedSets.count
        return Button {
            selectedID = entry.uuid
        } label: {
            HStack(spacing: 6) {
                if total > 0 && done == total {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.accent)
                }
                Text(entry.exerciseDisplayName)
                    .lineLimit(1)
                Text("\(done)/\(total)")
                    .foregroundStyle(Theme.tertiaryText)
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isSelected ? .white : Color(white: 0.75))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(isSelected ? Theme.raised : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .id(entry.uuid)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "dumbbell")
                .font(.system(size: 40))
                .foregroundStyle(Theme.accent)
            Text("No exercises yet")
                .font(.title3.weight(.semibold))
            Text("Add the exercises you want to do. Sets are prefilled from the last time you did them.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Button {
                showingPicker = true
            } label: {
                Label("Add exercises", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 8)
        }
        .padding(28)
        .card()
        .padding(.top, 24)
    }

    /// Once every set of an exercise is logged, offers the next exercise that still has sets.
    /// Sets themselves are logged by tapping their row.
    private func primaryAction(for entry: WorkoutEntry) -> some View {
        let group = SetGroups.group(containing: entry, in: entries)
        let isComplete = !entry.sortedSets.isEmpty && entry.sortedSets.allSatisfy(\.isDone)
        let nextEntry: WorkoutEntry? = {
            guard isComplete else { return nil }
            if group.count > 1, let next = SetGroups.nextSet(in: group)?.entry { return next }
            return entries.first { $0.order > (group.last ?? entry).order && $0.doneSets.count < $0.sortedSets.count }
        }()
        return Group {
            if let nextEntry {
                Button {
                    selectedID = nextEntry.uuid
                } label: {
                    Label("Next: \(nextEntry.exerciseDisplayName)", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                }
                .buttonStyle(SecondaryButtonStyle())
                .transition(.opacity)
            }
        }
    }

    private func loggerSheet(for set: WorkoutSet) -> some View {
        let entry = set.entry
        return SetLoggerSheet(
            set: set,
            exercise: entry?.exercise,
            setNumber: entry.map { position(of: set, in: $0) } ?? 1,
            onSave: { weightKg, reps in log(set, weightKg: weightKg, reps: reps) },
            onUndo: {
                set.isDone = false
                set.completedAt = nil
            }
        )
    }

    // MARK: Actions

    private func position(of set: WorkoutSet, in entry: WorkoutEntry) -> Int {
        (entry.sortedSets.firstIndex { $0 === set } ?? 0) + 1
    }

    private func log(_ set: WorkoutSet, weightKg: Double, reps: Int) {
        session.log(set, weightKg: weightKg, reps: reps)
    }

    private func add(_ exercises: [Exercise]) {
        var last: WorkoutEntry?
        for exercise in exercises {
            last = WorkoutBuilder.addEntry(for: exercise, to: workout, in: context)
        }
        if let first = exercises.first, let entry = workout.sortedEntries.first(where: { $0.exercise === first && $0.doneSets.isEmpty }) {
            selectedID = entry.uuid
        } else if let last {
            selectedID = last.uuid
        }
    }

    private func move(_ entry: WorkoutEntry, by offset: Int) {
        var ordered = entries
        guard let index = ordered.firstIndex(where: { $0 === entry }) else { return }
        let target = index + offset
        guard ordered.indices.contains(target) else { return }
        ordered.swapAt(index, target)
        for (order, item) in ordered.enumerated() { item.order = order }
        SetGroups.normalize(ordered)
    }

    private func remove(_ entry: WorkoutEntry) {
        if selectedEntry === entry { selectedID = nil }
        let remaining = entries.filter { $0 !== entry }
        context.delete(entry)
        SetGroups.normalize(remaining)
    }

    private func discard() {
        context.delete(workout)
        try? context.save()
    }

    private var finishTitle: String {
        workout.doneSets.isEmpty
            ? String(localized: "Nothing logged yet", bundle: .app, locale: .app)
            : String(localized: "Finish workout?", bundle: .app, locale: .app)
    }

    private var finishMessage: String {
        if workout.doneSets.isEmpty {
            return String(localized: "You have not completed any sets. You can keep training or discard this workout.", bundle: .app, locale: .app)
        }
        let pending = workout.allSets.filter { !$0.isDone }.count
        return pending == 0
            ? String(localized: "Great work. This workout will be saved to your history.", bundle: .app, locale: .app)
            : String(localized: "\(pending) unfinished sets will be removed.", bundle: .app, locale: .app)
    }
}

/// Every exercise of the workout with its sets, beside the sets on a wide display. Tapping one
/// opens it, as the chips do on a narrow one.
private struct ExercisePane: View {
    let entries: [WorkoutEntry]
    let selectedID: UUID?
    let onSelect: (WorkoutEntry) -> Void
    let onAdd: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Exercises")
                    .font(.title.weight(.semibold))
                    .frame(height: 52)
                    .padding(.top, 8)

                ForEach(SetGroups.runs(entries), id: \.first?.uuid) { run in
                    VStack(alignment: .leading, spacing: 4) {
                        if run.count > 1 {
                            Label(SetGroups.name(forCount: run.count), systemImage: "link")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 12)
                                .padding(.top, 8)
                        }
                        ForEach(run) { entry in
                            row(for: entry)
                        }
                    }
                    .padding(4)
                    .card(radius: 24)
                }

                Button(action: onAdd) {
                    Label("Add exercise", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accentMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func row(for entry: WorkoutEntry) -> some View {
        let sets = entry.sortedSets
        let done = entry.doneSets.count
        let isSelected = entry.uuid == selectedID
        return Button {
            onSelect(entry)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.exerciseDisplayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : Color(white: 0.8))
                        .lineLimit(2)
                    HStack(spacing: 4) {
                        ForEach(sets) { set in
                            Capsule()
                                .fill(set.isDone ? Theme.accent : Color.white.opacity(0.22))
                                .frame(width: 16, height: 5)
                        }
                    }
                }
                Spacer(minLength: 8)
                if !sets.isEmpty && done == sets.count {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                } else {
                    Text("\(done)/\(sets.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue("\(done) of \(sets.count) sets done")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.title
            configuration.icon
        }
    }
}

// MARK: - Entry card

private struct EntryCard: View {
    let entry: WorkoutEntry
    let workout: Workout
    let group: [WorkoutEntry]
    let canMoveUp: Bool
    let canMoveDown: Bool
    let canPairWithNext: Bool
    let onEdit: (WorkoutSet) -> Void
    let onShowProgress: () -> Void
    let onMove: (Int) -> Void
    let onPairWithNext: () -> Void
    let onUngroup: () -> Void
    let onRemove: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let sets = entry.sortedSets
        // Prefer the last time in this phase, so a high rep phase does not compare against heavy sets.
        let previous = (entry.exercise?.lastSession(before: workout, in: workout.phase)
            ?? entry.exercise?.lastSession(before: workout))?.sets ?? []

        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.exerciseDisplayName)
                        .font(.title3.weight(.semibold))
                    if let exercise = entry.exercise {
                        Text("\(exercise.muscle.title) · \(exercise.equipment.title)")
                            .font(.subheadline)
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    if group.count > 1 {
                        Label(groupText, systemImage: "link")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 4)
                    }
                }
                Spacer()
                Menu {
                    Button("Progress", systemImage: "chart.line.uptrend.xyaxis", action: onShowProgress)
                    Menu("Rest \(settings.restText(entry.restSeconds ?? settings.restSeconds))", systemImage: "timer") {
                        Picker("Rest", selection: Binding(get: { entry.restSeconds ?? 0 }, set: { entry.restSeconds = $0 == 0 ? nil : $0 })) {
                            Text("Default (\(settings.restText(settings.restSeconds)))").tag(0)
                            ForEach(AppSettings.restOptions, id: \.self) { seconds in
                                Text(settings.restText(seconds)).tag(seconds)
                            }
                        }
                    }
                    Button("Move earlier", systemImage: "arrow.up") { onMove(-1) }
                        .disabled(!canMoveUp)
                    Button("Move later", systemImage: "arrow.down") { onMove(1) }
                        .disabled(!canMoveDown)
                    Divider()
                    if canPairWithNext {
                        Button("Pair with next exercise", systemImage: "link", action: onPairWithNext)
                    }
                    if group.count > 1 {
                        Button(ungroupTitle, systemImage: "minus.circle", action: onUngroup)
                    }
                    Divider()
                    Button("Remove exercise", systemImage: "trash", role: .destructive, action: onRemove)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 36, height: 36)
                        .background(Theme.raised, in: Circle())
                }
                .accessibilityLabel("Exercise actions")
            }
            .padding(.bottom, 8)

            ForEach(Array(sets.enumerated()), id: \.element.uuid) { index, set in
                Divider().overlay(Theme.separator)
                SetRow(
                    number: index + 1,
                    set: set,
                    previous: previous.indices.contains(index) ? previous[index] : nil,
                    equipment: entry.exercise?.equipment
                )
                .contentShape(Rectangle())
                .onTapGesture { onEdit(set) }
                .contextMenu {
                    if set.isDone {
                        Button("Mark as not done", systemImage: "arrow.uturn.backward") {
                            set.isDone = false
                            set.completedAt = nil
                        }
                    }
                    Button("Duplicate set", systemImage: "plus.square.on.square") {
                        duplicate(set)
                    }
                    Button("Delete set", systemImage: "trash", role: .destructive) {
                        delete(set)
                    }
                }
            }

            Divider().overlay(Theme.separator)
            Button {
                WorkoutBuilder.addSet(to: entry, in: context)
            } label: {
                Label("Add set", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accentMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .card(radius: 32)
    }

    private var groupText: String {
        let others = group.filter { $0 !== entry }.compactMap(\.exercise?.displayName)
        let kind = SetGroups.name(forCount: group.count)
        let names = others.formatted(.list(type: .and).locale(.app))
        return String(localized: "\(kind) with \(names)", bundle: .app, locale: .app, comment: "A biset, triset or giant set with the other exercises in it")
    }

    private var ungroupTitle: LocalizedStringKey {
        switch group.count {
        case 2: "Remove from biset"
        case 3: "Remove from triset"
        default: "Remove from giant set"
        }
    }

    private func duplicate(_ set: WorkoutSet) {
        for later in entry.sortedSets where later.order > set.order { later.order += 1 }
        let copy = WorkoutSet(order: set.order + 1, weightKg: set.weightKg, reps: set.reps)
        context.insert(copy)
        copy.entry = entry
    }

    private func delete(_ set: WorkoutSet) {
        context.delete(set)
    }
}

private struct SetRow: View {
    let number: Int
    let set: WorkoutSet
    let previous: WorkoutSet?
    let equipment: Equipment?

    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Set \(number)")
                    .font(.title3)
                    .foregroundStyle(Color(white: 0.85))
                Text(previousText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 8) {
                    if set.isDone {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Theme.accent)
                    }
                    Text(settings.setText(weightKg: set.weightKg, reps: set.reps, equipment: equipment))
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(set.isDone ? Color.white : Theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                if equipment == .barbell, let plates = settings.plateText(forKg: set.weightKg) {
                    Text(plates)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .padding(.vertical, 16)
    }

    private var previousText: String {
        guard let previous else { return String(localized: "No previous", bundle: .app, locale: .app, comment: "No set from an earlier workout to compare with") }
        let text = settings.setText(weightKg: previous.weightKg, reps: previous.reps, equipment: equipment)
        return String(localized: "Last \(text)", bundle: .app, locale: .app, comment: "The same set in the previous workout, such as Last 60 kg × 10")
    }
}

private extension WorkoutEntry {
    /// The exercise's name in the app's language, for entries whose exercise was deleted too.
    var exerciseDisplayName: String {
        exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app)
    }
}

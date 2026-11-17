import SwiftData
import SwiftUI

struct HistoryView: View {
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var allWorkouts: [Workout]

    @Query(sort: \Program.startedAt, order: .reverse) private var programs: [Program]

    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    /// Program to show, or nil for all of them.
    @State private var programID: PersistentIdentifier?
    @State private var workoutToDelete: Workout?
    /// The open workout, kept above the split view so folding and unfolding keep it.
    @SceneStorage("history.selection") private var selectionID: String?
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    private var selection: Binding<UUID?> { Binding(storage: $selectionID) }

    private var selectedWorkout: Workout? {
        guard let id = selection.wrappedValue else { return nil }
        return allWorkouts.first { $0.uuid == id }
    }

    private var selectedProgram: Program? {
        programs.first { $0.persistentModelID == programID }
    }

    private var workouts: [Workout] {
        guard let programID else { return allWorkouts }
        return allWorkouts.filter { $0.program?.persistentModelID == programID }
    }

    /// The month the calendar shows, as its era, year and month rather than an instant, so it stays the
    /// same month when the time zone changes.
    @State private var shownMonth = Calendar.current.dateComponents([.era, .year, .month], from: .now)
    /// The day picked in the calendar, or nil for the whole month.
    @State private var day: Date?

    /// Read so the view redraws in a new time zone, since the dates below use the current calendar.
    @Environment(\.timeZone) private var timeZone

    private var calendar: Calendar { .current }

    /// The first day of the month shown, in the current time zone.
    private var month: Date {
        calendar.date(from: shownMonth) ?? .now
    }

    private var monthBinding: Binding<Date> {
        Binding(get: { month }, set: { shownMonth = calendar.dateComponents([.era, .year, .month], from: $0) })
    }

    /// Workouts per day, keyed by the start of the day.
    private var dayCounts: [Date: Int] {
        Dictionary(grouping: workouts) { calendar.startOfDay(for: $0.startedAt) }.mapValues(\.count)
    }

    /// Months that have workouts, newest first, with how many.
    private var months: [(Date, Int)] {
        let grouped = Dictionary(grouping: workouts) { workout in
            calendar.dateInterval(of: .month, for: workout.startedAt)?.start ?? workout.startedAt
        }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0]?.count ?? 0) }
    }

    /// From the first month with a workout to the current one.
    private var monthRange: ClosedRange<Date> {
        let current = calendar.dateInterval(of: .month, for: .now)?.start ?? .now
        let earliest = months.last?.0 ?? current
        let latest = months.first?.0 ?? current
        return min(earliest, current)...max(latest, current)
    }

    /// The workouts of the picked day, or of the month shown.
    private var shownWorkouts: [Workout] {
        let interval = calendar.dateInterval(of: day == nil ? .month : .day, for: day ?? month)
        guard let interval else { return [] }
        return workouts.filter { interval.contains($0.startedAt) && $0.startedAt < interval.end }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            workoutList
        } detail: {
            if let workout = selectedWorkout {
                WorkoutDetailView(workout: workout)
            } else {
                ContentUnavailableView(
                    "No workout selected",
                    systemImage: "calendar",
                    description: Text("Pick a workout to see its sets.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
            }
        }
        .listDetailColumns($columnVisibility)
        .onChange(of: timeZone) {
            // The picked day is an instant from the old zone, where it may fall on another date.
            day = nil
        }
        .onChange(of: allWorkouts.count) {
            // The open workout was deleted: go back to the list.
            if selection.wrappedValue != nil, selectedWorkout == nil { selectionID = nil }
        }
    }

    private var workoutList: some View {
        Group {
            if workouts.isEmpty {
                let title: LocalizedStringKey = programID == nil ? "No workouts yet" : "No workouts in this program"
                ContentUnavailableView(
                    title,
                    systemImage: "calendar",
                    description: Text("Finished workouts show up here.")
                )
            } else {
                List(selection: selection) {
                    HistoryCalendar(month: monthBinding, day: $day, counts: dayCounts, months: months, range: monthRange)
                        // Edge to edge in the row, so the card lines up with the workout cards below.
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 12, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    Section {
                        if shownWorkouts.isEmpty {
                            (day == nil ? Text("No workouts in \(month, format: .dateTime.month(.wide)).") : Text("No workouts on this day."))
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                                .listRowBackground(Theme.card)
                        }
                        ForEach(shownWorkouts) { workout in
                            NavigationLink(value: workout.uuid) {
                                WorkoutRow(workout: workout)
                            }
                            .listRowBackground(selection.wrappedValue == workout.uuid ? Theme.raised : Theme.card)
                            // Not a full swipe: deleting asks for confirmation first.
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Delete", systemImage: "trash") { workoutToDelete = workout }
                                    .tint(.red)
                            }
                        }
                    } header: {
                        HStack {
                            if let day {
                                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                                Spacer()
                                Button("Show month") { self.day = nil }
                                    .foregroundStyle(Theme.accent)
                                    .buttonStyle(.plain)
                            } else {
                                Text(month, format: .dateTime.month(.wide).year())
                                Spacer()
                                Text(counted(shownWorkouts.count, .workouts))
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(Theme.background)
        .navigationTitle(selectedProgram?.displayName ?? String(localized: "History", bundle: .app, locale: .app))
        .toolbar {
            if programs.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Program", selection: $programID) {
                            Text("All programs").tag(PersistentIdentifier?.none)
                            ForEach(programs) { program in
                                Text(program.displayName).tag(Optional(program.persistentModelID))
                            }
                        }
                    } label: {
                        Label("Filter by program", systemImage: programID == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete \(workoutToDelete?.displayName ?? String(localized: "workout", bundle: .app, locale: .app))?",
            isPresented: Binding(get: { workoutToDelete != nil }, set: { if !$0 { workoutToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete workout", role: .destructive) {
                if let workoutToDelete {
                    context.delete(workoutToDelete)
                    try? context.save()
                }
            }
        } message: {
            if let workout = workoutToDelete {
                Text("\(workout.startedAt, format: Date.FormatStyle(date: .abbreviated, time: .omitted)), \(counted(workout.doneSets.count, .sets)). This cannot be undone.")
            }
        }
    }
}

private struct WorkoutRow: View {
    let workout: Workout
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(workout.displayName)
                    .font(.headline)
                Spacer()
                Text(settings.volume(workout.volumeKg))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.accentMuted)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("\(workout.startedAt, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)) · \(Duration.seconds(workout.duration), format: .units(allowed: [.hours, .minutes], width: .abbreviated)) · \(counted(workout.doneSets.count, .sets))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                if let effort = workout.effort {
                    Spacer(minLength: 8)
                    Text("Effort \(effort)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize()
                        .accessibilityLabel("Effort \(effort), \(SessionEffort.label(for: effort))")
                }
            }
            Text(workout.sortedEntries.compactMap(\.exercise?.displayName).joined(separator: ", "))
                .font(.footnote)
                .foregroundStyle(Theme.tertiaryText)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}

struct WorkoutDetailView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var workout: Workout

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil })
    private var activeWorkouts: [Workout]

    @State private var editingSet: WorkoutSet?
    @State private var ratingWorkout: Workout?
    @State private var showingDelete = false
    @State private var showingBusy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.startedAt, format: Date.FormatStyle(date: .complete, time: .shortened))
                    if let program = workout.program {
                        Text([program.displayName, workout.routine?.displayName, workout.phaseDisplayName].compactMap { $0 }.joined(separator: " · "))
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)

                LazyVGrid(columns: StatTile.columns(3, for: typeSize), spacing: 12) {
                    StatTile(title: "Time", value: workout.durationText)
                    StatTile(title: "Volume", value: settings.volume(workout.volumeKg))
                    StatTile(title: "Sets", value: "\(workout.doneSets.count)")
                }

                EffortCard(workout: workout) { ratingWorkout = workout }

                ForEach(SetGroups.runs(workout.sortedEntries), id: \.first?.persistentModelID) { run in
                    VStack(alignment: .leading, spacing: 0) {
                        if run.count > 1 {
                            Label(SetGroups.name(forCount: run.count), systemImage: "link")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .padding(.bottom, 10)
                        }
                        ForEach(run) { entry in
                            entrySection(entry)
                                .padding(.bottom, entry === run.last ? 0 : 18)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(radius: 24)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle(workout.displayName)
        .toolbar {
            // Symbols and titles, so the actions can join a vertical bar on iPhone Duo.
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Repeat workout", systemImage: "arrow.clockwise") { repeatWorkout() }
                Button("Delete workout", systemImage: "trash", role: .destructive) { showingDelete = true }
            }
        }
        .sheet(item: $editingSet) { set in
            SetLoggerSheet(
                set: set,
                exercise: set.entry?.exercise,
                setNumber: (set.entry?.sortedSets.firstIndex { $0 === set } ?? 0) + 1,
                onSave: { weightKg, reps in
                    set.weightKg = weightKg
                    set.reps = reps
                }
            )
        }
        .sheet(item: $ratingWorkout) { workout in
            EffortSheet(workout: workout)
        }
        .confirmationDialog("Delete this workout?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) {
                context.delete(workout)
                dismiss()
            }
        }
        .alert("Workout in progress", isPresented: $showingBusy) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Finish or discard your current workout before starting another one.")
        }
    }

    private func entrySection(_ entry: WorkoutEntry) -> some View {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.exercise?.displayName ?? String(localized: "Exercise", bundle: .app, locale: .app))
                            .font(.headline)
                            .padding(.bottom, 10)
                        ForEach(Array(entry.sortedSets.enumerated()), id: \.element.persistentModelID) { index, set in
                            Divider().overlay(Theme.separator)
                            Button {
                                editingSet = set
                            } label: {
                                HStack {
                                    Text(verbatim: "\(index + 1)")
                                        .foregroundStyle(Theme.tertiaryText)
                                        .frame(width: 24, alignment: .leading)
                                    Text(settings.setText(weightKg: set.weightKg, reps: set.reps, equipment: entry.exercise?.equipment))
                                        .monospacedDigit()
                                    Spacer()
                                    if set.e1RM > 0 {
                                        Text("e1RM \(settings.estimate(set.e1RM))")
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(Theme.secondaryText)
                                    }
                                }
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
    }

    private func repeatWorkout() {
        guard activeWorkouts.isEmpty else {
            showingBusy = true
            return
        }
        WorkoutBuilder.repeatWorkout(workout, in: context)
        router.tab = .train
    }
}

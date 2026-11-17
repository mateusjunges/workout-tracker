import SwiftData
import SwiftUI

/// Screens pushed in Settings by value, so they survive the rebuild when the language changes.
enum SettingsRoute: Hashable {
    case language
}

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LanguagePreference.self) private var language
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    @Query(sort: \Phase.order) private var phases: [Phase]

    @State private var exportDocument: BackupDocument?
    @State private var showingImporter = false
    @State private var alertMessage: String?
    @State private var editingPhase: Phase?
    @State private var creatingPhase = false
    @State private var phaseToDelete: Phase?
    /// True while the second pane sits beside the first, as on the open inner display of iPhone Duo.
    @State private var libraryFitsBeside = false
    /// Set when turning phase reminders on found notifications turned off for the app.
    @State private var notificationsDenied = false

    private var iCloudAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    var body: some View {
        @Bindable var router = router

        NavigationStack(path: $router.settingsPath) {
            panes
                .navigationTitle("Settings")
                .fileExporter(
                    isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
                    document: exportDocument,
                    contentType: .json,
                    defaultFilename: String(localized: "Workouts \(Date.now.formatted(.iso8601.year().month().day()))", bundle: .app, locale: .app, comment: "File name of an exported backup, followed by the date")
                ) { result in
                    if case .failure(let error) = result { alertMessage = error.localizedDescription }
                }
                .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
                    importBackup(result)
                }
                .navigationDestination(for: SettingsRoute.self) { route in
                    switch route {
                    case .language: LanguageView()
                    }
                }
                .sheet(item: $editingPhase) { phase in
                    PhaseFormSheet(phase: phase)
                }
                .sheet(isPresented: $creatingPhase) {
                    PhaseFormSheet(phase: nil)
                }
                .confirmationDialog(
                    phaseToDelete.map { Text("Delete \($0.displayName)?") } ?? Text("Delete phase?"),
                    isPresented: Binding(get: { phaseToDelete != nil }, set: { if !$0 { phaseToDelete = nil } }),
                    titleVisibility: .visible
                ) {
                    Button("Delete phase", role: .destructive) {
                        if let phaseToDelete { context.delete(phaseToDelete) }
                    }
                } message: {
                    Text("Routine overrides for this phase are removed and a program using it will ask you to choose another. Past workouts keep its name.")
                }
                .alert("Backup", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: alertMessage ?? "")
                }
        }
    }

    /// The settings in one form, or two side by side when there is room. On iPhone Duo the
    /// arrangement puts one on each side of the fold when the phone is partly folded, which keeps
    /// the wide controls off the crease. Closed, or taller than wide, the first form holds it all.
    @ViewBuilder
    private var panes: some View {
        if #available(iOS 27.1, *) {
            ArrangementView {
                form {
                    trainingSections
                    if !libraryFitsBeside {
                        librarySections
                    }
                }
            } secondary: {
                form { librarySections }
                    // Flat, nothing else separates the two panes.
                    .contentMargins(.leading, 16, for: .scrollContent)
            }
            .arrangementViewStyle(.split.axes(.horizontal))
            .arrangementFitsBeside($libraryFitsBeside)
        } else {
            form {
                trainingSections
                librarySections
            }
        }
    }

    private func form<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Form(content: content)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
    }

    @ViewBuilder
    private var trainingSections: some View {
        @Bindable var settings = settings

        Section {
            NavigationLink(value: SettingsRoute.language) {
                LabeledContent("Language", value: language.choice.nativeName)
            }
            .listRowBackground(Theme.card)
        }

        Section {
            Picker("Weight unit", selection: $settings.unit) {
                ForEach(WeightUnit.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Theme.card)

            Picker("Dumbbell and machine step", selection: $settings.weightStep) {
                ForEach(settings.unit.stepOptions, id: \.self) { step in
                    Text(verbatim: "\(settings.number(step)) \(settings.unit.rawValue)").tag(step)
                }
            }
            .listRowBackground(Theme.card)
        } header: {
            Text("Units")
        } footer: {
            Text("Barbell weights start at the bar and go up by your smallest pair of plates, so every weight can be loaded. Dumbbells, machines and cables go up by this step.")
        }

        Section {
            Picker("Bar weight", selection: $settings.barWeight) {
                ForEach(settings.unit.barOptions, id: \.self) { bar in
                    Text(verbatim: "\(settings.number(bar)) \(settings.unit.rawValue)").tag(bar)
                }
            }
            .listRowBackground(Theme.card)

            VStack(alignment: .leading, spacing: 12) {
                Text("Available plates")
                PlateGrid()
            }
            .padding(.vertical, 6)
            .listRowBackground(Theme.card)
        } header: {
            Text("Barbell")
        } footer: {
            Text("Used to show the plates to load on each side for barbell exercises.")
        }

        Section {
            Toggle("Start after each set", isOn: $settings.autoStartRest)
                .listRowBackground(Theme.card)
            Picker("Default rest", selection: $settings.restSeconds) {
                ForEach(AppSettings.restOptions, id: \.self) { seconds in
                    Text(settings.restText(seconds)).tag(seconds)
                }
            }
            .listRowBackground(Theme.card)
        } header: {
            Text("Rest timer")
        } footer: {
            Text("Each exercise in a routine can have its own rest time. Exercises without one use this default, as do exercises added during a workout.")
        }

        Section {
            Toggle("Phase reminders", isOn: Binding(get: { settings.phaseReminders }, set: setPhaseReminders))
                .listRowBackground(Theme.card)
        } header: {
            Text("Reminders")
        } footer: {
            notificationsDenied
                ? Text("Notifications are off for Workouts. Turn them on in the Settings app first.")
                : Text("A notification on the morning your current phase has run its weeks.")
        }
    }

    @ViewBuilder
    private var librarySections: some View {
        Section {
            ForEach(phases) { phase in
                Button {
                    editingPhase = phase
                } label: {
                    HStack {
                        Text(phase.displayName)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(phase.sets) sets × \(phase.reps) reps")
                            .foregroundStyle(Theme.secondaryText)
                            .monospacedDigit()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                }
                .listRowBackground(Theme.card)
                .swipeActions {
                    Button("Delete", role: .destructive) { phaseToDelete = phase }
                        .tint(.red)
                }
            }
            Button("New phase", systemImage: "plus") { creatingPhase = true }
                .listRowBackground(Theme.card)
        } header: {
            Text("Phases")
        } footer: {
            Text("The default sets and reps for every exercise in a phase. A routine can still override single exercises. Changes apply to workouts you start from now on.")
        }

        Section("Library") {
            NavigationLink("Exercises") { ExerciseLibraryView() }
                .listRowBackground(Theme.card)
        }

        Section {
            HStack {
                Label("iCloud sync", systemImage: iCloudAvailable ? "checkmark.icloud" : "icloud.slash")
                Spacer()
                (iCloudAvailable ? Text("On") : Text("Signed out"))
                    .foregroundStyle(iCloudAvailable ? Theme.accent : Theme.secondaryText)
            }
            .listRowBackground(Theme.card)

            Button("Export backup", systemImage: "square.and.arrow.up", action: export)
                .listRowBackground(Theme.card)
            Button("Import backup", systemImage: "square.and.arrow.down") { showingImporter = true }
                .listRowBackground(Theme.card)
        } header: {
            Text("Data")
        } footer: {
            iCloudAvailable
                ? Text("Workouts, routines and settings sync through your private iCloud account. A backup is a separate file you keep; importing one only adds what is missing.")
                : Text("Sign in to iCloud in the Settings app to sync across devices. You can still export a backup file.")
        }

        Section {
            Button("Replay setup", systemImage: "sparkles") { router.onboarding = .replay }
                .listRowBackground(Theme.card)
        } header: {
            Text("Getting started")
        } footer: {
            Text("Walks through programs, phases and weights again, and can set up a new program from a template.")
        }
    }

    private func setPhaseReminders(_ isOn: Bool) {
        guard isOn else {
            settings.phaseReminders = false
            return
        }
        Task {
            let granted = await PhaseReminder.requestPermission()
            settings.phaseReminders = granted
            notificationsDenied = !granted
        }
    }

    private func export() {
        do {
            exportDocument = BackupDocument(data: try Backup.make(from: context).encoded())
        } catch {
            alertMessage = String(localized: "Could not create the backup: \(error.localizedDescription)", bundle: .app, locale: .app)
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let backup = try Backup.decode(Data(contentsOf: url))
            alertMessage = try backup.restore(into: context).message
        } catch {
            alertMessage = String(localized: "Could not import the backup: \(error.localizedDescription)", bundle: .app, locale: .app)
        }
    }
}

/// The plates the user owns, toggled on and off. Also used by the first-run setup.
struct PlateGrid: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
            ForEach(settings.unit.allPlates, id: \.self) { plate in
                let enabled = settings.plates.contains(plate)
                Button {
                    var plates = settings.plates
                    if enabled {
                        plates.removeAll { $0 == plate }
                    } else {
                        plates.append(plate)
                    }
                    settings.plates = plates
                } label: {
                    Text(settings.number(plate))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(enabled ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(enabled ? Theme.accent : Theme.raised, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(settings.number(plate)) \(settings.unit.rawValue) plate"))
                .accessibilityAddTraits(enabled ? .isSelected : [])
            }
        }
    }
}

struct ExerciseLibraryView: View {
    @Query private var exercises: [Exercise]
    @Environment(\.modelContext) private var context

    @State private var search = ""
    @State private var muscle: MuscleGroup?
    @State private var editing: Exercise?
    @State private var showingNew = false
    @State private var pendingDelete: Exercise?

    private var filtered: [Exercise] {
        exercises
            .filter { (muscle == nil || $0.muscle == muscle) && $0.matches(search) }
            .sortedByDisplayName()
    }

    var body: some View {
        List {
            Section {
                MuscleFilter(selection: $muscle)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section("\(filtered.count) exercises") {
                ForEach(filtered) { exercise in
                    Button {
                        editing = exercise
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.displayName)
                                    .foregroundStyle(.white)
                                Text("\(exercise.muscle.title) · \(exercise.equipment.title)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            Spacer()
                            let count = exercise.sessions.count
                            if count > 0 {
                                Text("\(count)×")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                    .swipeActions {
                        Button("Delete", role: .destructive) { pendingDelete = exercise }
                            .tint(.red)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .searchable(text: $search, prompt: "Search exercises")
        .navigationTitle("Exercises")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New exercise", systemImage: "plus") { showingNew = true }
            }
        }
        .sheet(item: $editing) { exercise in
            ExerciseFormView(exercise: exercise)
        }
        .sheet(isPresented: $showingNew) {
            ExerciseFormView(exercise: nil, initialName: search)
        }
        .confirmationDialog(
            pendingDelete.map { Text("Delete \($0.displayName)?") } ?? Text("Delete exercise?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete exercise", role: .destructive) {
                if let pendingDelete { context.delete(pendingDelete) }
            }
        } message: {
            Text("This also removes it from routines and deletes every set you logged for it.")
        }
    }
}

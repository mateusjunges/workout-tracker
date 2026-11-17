import SwiftData
import SwiftUI

struct ExercisePickerView: View {
    /// Picks one exercise and closes right away, used to replace an exercise.
    let singleSelection: Bool
    /// Already in the app's language.
    let title: String
    let onPick: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var search = ""
    @State private var muscle: MuscleGroup?
    @State private var selected: [Exercise] = []
    @State private var showingNew = false

    init(
        title: String = String(localized: "Add exercises", bundle: .app, locale: .app),
        singleSelection: Bool = false,
        muscle: MuscleGroup? = nil,
        onPick: @escaping ([Exercise]) -> Void
    ) {
        self.title = title
        self.singleSelection = singleSelection
        self.onPick = onPick
        _muscle = State(initialValue: muscle)
    }

    private var filtered: [Exercise] {
        exercises
            .filter { exercise in
                (muscle == nil || exercise.muscle == muscle) && exercise.matches(search)
            }
            .sortedByDisplayName()
    }

    private var groups: [(MuscleGroup, [Exercise])] {
        let grouped = Dictionary(grouping: filtered, by: \.muscle)
        return MuscleGroup.allCases.compactMap { group in
            grouped[group].map { (group, $0) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    MuscleFilter(selection: $muscle)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                ForEach(groups, id: \.0) { group, items in
                    Section(group.title) {
                        ForEach(items) { exercise in
                            row(for: exercise)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if !singleSelection {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            onPick(selected)
                            dismiss()
                        } label: {
                            selected.isEmpty ? Text("Add") : Text("Add (\(selected.count))")
                        }
                        .disabled(selected.isEmpty)
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        showingNew = true
                    } label: {
                        Label("New exercise", systemImage: "plus")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
            .sheet(isPresented: $showingNew) {
                ExerciseFormView(exercise: nil, initialName: search) { exercise in
                    if singleSelection {
                        onPick([exercise])
                        dismiss()
                    } else {
                        selected.append(exercise)
                    }
                }
            }
        }
    }

    private func row(for exercise: Exercise) -> some View {
        let index = selected.firstIndex { $0 === exercise }
        return Button {
            if singleSelection {
                onPick([exercise])
                dismiss()
            } else if let index {
                selected.remove(at: index)
            } else {
                selected.append(exercise)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.displayName)
                        .foregroundStyle(.white)
                    Text(exercise.equipment.title)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if !singleSelection {
                    selectionBadge(index)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.card)
    }

    private func selectionBadge(_ index: Int?) -> some View {
        ZStack {
            Circle()
                .strokeBorder(index == nil ? Theme.raised : Theme.accent, lineWidth: 2)
                .background(Circle().fill(index == nil ? Color.clear : Theme.accent))
            if let index {
                Text("\(index + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.black)
            }
        }
        .frame(width: 26, height: 26)
    }
}

extension Exercise {
    /// Whether a search matches the name shown or the stored one, so a built-in exercise is found
    /// in either language. An empty search matches everything.
    func matches(_ search: String) -> Bool {
        search.isEmpty || displayName.localizedCaseInsensitiveContains(search) || name.localizedCaseInsensitiveContains(search)
    }
}

extension Sequence where Element == Exercise {
    /// Alphabetical by the name shown, which for built-in exercises depends on the language.
    func sortedByDisplayName() -> [Exercise] {
        map { ($0, $0.displayName) }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
            .map(\.0)
    }
}

struct MuscleFilter: View {
    @Binding var selection: MuscleGroup?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(String(localized: "All", bundle: .app, locale: .app, comment: "Filter chip showing every muscle group"), isSelected: selection == nil) { selection = nil }
                ForEach(MuscleGroup.allCases) { group in
                    chip(group.title, isSelected: selection == group) { selection = group }
                }
            }
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? Color.black : Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? Theme.accent : Theme.raised, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ExerciseFormView: View {
    let exercise: Exercise?
    var initialName = ""
    var onSave: ((Exercise) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var muscle: MuscleGroup = .chest
    @State private var equipment: Equipment = .barbell
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    Picker("Muscle group", selection: $muscle) {
                        ForEach(MuscleGroup.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Equipment", selection: $equipment) {
                        ForEach(Equipment.allCases) { Text($0.title).tag($0) }
                    }
                } footer: {
                    Text("Barbell exercises show the plates to load on each side.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(exercise == nil ? Text("New exercise") : Text("Edit exercise"))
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
                guard !loaded else { return }
                loaded = true
                if let exercise {
                    name = exercise.displayName
                    muscle = exercise.muscle
                    equipment = exercise.equipment
                } else {
                    name = initialName
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let target: Exercise
        if let exercise {
            target = exercise
            let edited = BuiltInName.edited(trimmed, stored: exercise.name)
            if edited != target.name { target.name = edited }
            target.muscle = muscle
            target.equipment = equipment
        } else {
            target = Exercise(name: trimmed, muscle: muscle, equipment: equipment)
            context.insert(target)
        }
        onSave?(target)
        dismiss()
    }
}

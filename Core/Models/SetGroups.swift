import Foundation

/// Something that can be linked to its neighbours to form a biset, triset or giant set.
protocol Groupable: AnyObject {
    var groupID: UUID? { get set }
}

extension WorkoutEntry: Groupable {}
extension RoutineItem: Groupable {}

/// A group is a run of adjacent items sharing the same `groupID`.
enum SetGroups {
    static func runs<T: Groupable>(_ ordered: [T]) -> [[T]] {
        var result: [[T]] = []
        for item in ordered {
            if let id = item.groupID, let previous = result.last?.last, previous.groupID == id {
                result[result.count - 1].append(item)
            } else {
                result.append([item])
            }
        }
        return result
    }

    static func group<T: Groupable>(containing item: T, in ordered: [T]) -> [T] {
        runs(ordered).first { run in run.contains { $0 === item } } ?? [item]
    }

    static func isPairedWithNext<T: Groupable>(_ item: T, in ordered: [T]) -> Bool {
        guard let index = ordered.firstIndex(where: { $0 === item }), index + 1 < ordered.count,
              let id = item.groupID else { return false }
        return ordered[index + 1].groupID == id
    }

    /// Links an item with the one after it, merging their groups if either already had one.
    static func pairWithNext<T: Groupable>(_ item: T, in ordered: [T]) {
        guard let index = ordered.firstIndex(where: { $0 === item }), index + 1 < ordered.count else { return }
        let next = ordered[index + 1]
        let merged = Set([item.groupID, next.groupID].compactMap { $0 })
        let id = item.groupID ?? next.groupID ?? UUID()
        for other in ordered {
            if let current = other.groupID, merged.contains(current) {
                other.groupID = id
            }
        }
        item.groupID = id
        next.groupID = id
        normalize(ordered)
    }

    /// Breaks the link between an item and the one after it.
    static func splitFromNext<T: Groupable>(_ item: T, in ordered: [T]) {
        guard let index = ordered.firstIndex(where: { $0 === item }), item.groupID != nil else { return }
        let id = UUID()
        for other in ordered[(index + 1)...] {
            guard other.groupID == item.groupID else { break }
            other.groupID = id
        }
        normalize(ordered)
    }

    static func removeFromGroup<T: Groupable>(_ item: T, in ordered: [T]) {
        item.groupID = nil
        normalize(ordered)
    }

    /// Clears single item groups and gives every run its own identifier.
    static func normalize<T: Groupable>(_ ordered: [T]) {
        var seen: Set<UUID> = []
        for run in runs(ordered) {
            guard let id = run.first?.groupID else { continue }
            if run.count == 1 {
                run[0].groupID = nil
            } else if seen.contains(id) {
                let fresh = UUID()
                run.forEach { $0.groupID = fresh }
                seen.insert(fresh)
            } else {
                seen.insert(id)
            }
        }
    }

    static func name(forCount count: Int) -> String {
        switch count {
        case 2: return String(localized: "Biset", bundle: .app, locale: .app, comment: "Two exercises done back to back")
        case 3: return String(localized: "Triset", bundle: .app, locale: .app, comment: "Three exercises done back to back")
        default: return String(localized: "Giant set", bundle: .app, locale: .app, comment: "Four or more exercises done back to back")
        }
    }

    // MARK: Workout flow

    /// The next set to perform, alternating between exercises: A1, B1, A2, B2...
    static func nextSet(in group: [WorkoutEntry]) -> WorkoutSet? {
        let sets = group.map(\.sortedSets)
        let rounds = sets.map(\.count).max() ?? 0
        for round in 0..<rounds {
            for exerciseSets in sets where round < exerciseSets.count && !exerciseSets[round].isDone {
                return exerciseSets[round]
            }
        }
        return nil
    }

    /// Whether every exercise in the group has finished the given round, which is when rest starts.
    static func isRoundComplete(_ round: Int, in group: [WorkoutEntry]) -> Bool {
        !group.contains { entry in
            entry.sortedSets.prefix(round + 1).contains { !$0.isDone }
        }
    }
}

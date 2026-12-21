import CommonplaceCore
import Foundation

enum ListGrouping: String, CaseIterable {
    case date = "Date"
    case binder = "Binder"
    case book = "Book"
    case none = "None"

    /// Inside one book, grouping by book would only repeat its title, so the list goes by date. The choice itself
    /// is kept for the places where it applies.
    func effective(inBook: Bool) -> ListGrouping { inBook && self == .book ? .date : self }
}
enum ListSorting: String, CaseIterable {
    case edited = "Last Edited"
    case title = "Title"
}

/// One line of the note list: a heading or a note. The list's state is the model's (`NotesModel.groups`); a table only
/// draws these lines.
enum ListRow: Equatable {
    case heading(id: String, title: String)
    case note(NoteHit)

    /// What stays the same when the line's words change: the table keeps and moves a row by this.
    var id: String {
        switch self {
        case .heading(let id, _): "h-" + id
        case .note(let hit): "n-" + hit.meta.id
        }
    }

    var hit: NoteHit? {
        if case .note(let hit) = self { hit } else { nil }
    }

    /// The lines for the groups the core made, or for a search: one heading and the notes found.
    static func rows(
        groups: [NoteGroup], notes: [NoteHit], query: String, now: Date, calendar: Calendar,
        grouping: ListGrouping = .date, sorting: ListSorting = .edited,
        roles: LibraryRoles = LibraryRoles()
    )
        -> [ListRow]
    {
        func ordered(_ hits: [NoteHit]) -> [NoteHit] {
            hits.sorted { a, b in
                if sorting == .title {
                    let order = a.meta.title.localizedStandardCompare(b.meta.title)
                    if order != .orderedSame { return order == .orderedAscending }
                } else if a.meta.modifiedMs != b.meta.modifiedMs {
                    return a.meta.modifiedMs > b.meta.modifiedMs
                }
                return a.meta.path.localizedStandardCompare(b.meta.path) == .orderedAscending
            }
        }
        if !query.isEmpty && grouping == .date {
            guard !notes.isEmpty else { return [] }
            return [.heading(id: "results", title: "\(notes.count) found")] + ordered(notes).map(ListRow.note)
        }
        switch grouping {
        case .none:
            return ordered(notes).map(ListRow.note)
        case .binder:
            let byFolder = Dictionary(grouping: notes) { NoteFolders(path: $0.meta.path).line }
            return byFolder.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.flatMap {
                folder in
                [ListRow.heading(id: "binder-" + folder, title: folder.isEmpty ? "Loose Notes" : folder)]
                    + ordered(byFolder[folder] ?? []).map(ListRow.note)
            }
        case .book:
            // The nearest folder known as a book; a note outside one keeps its folder line.
            func book(of hit: NoteHit) -> String {
                let folders = NoteFolders(path: hit.meta.path).names
                for end in stride(from: folders.count, through: 1, by: -1)
                where roles.isBook(folders.prefix(end).joined(separator: "/")) {
                    return folders.prefix(end).joined(separator: "/")
                }
                return folders.joined(separator: "/")
            }
            let byBook = Dictionary(grouping: notes, by: book)
            return byBook.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.flatMap {
                path in
                let title = path.isEmpty ? "Loose Notes" : path.split(separator: "/").joined(separator: " › ")
                return [ListRow.heading(id: "book-" + path, title: title)]
                    + ordered(byBook[path] ?? []).map(ListRow.note)
            }
        case .date:
            return groups.flatMap { group in
                [ListRow.heading(id: group.listID, title: group.title(now: now, calendar: calendar))]
                    + ordered(group.notes).map(ListRow.note)
            }
        }

    }
}

/// How to get from one list of line ids to the next with the fewest visible changes, as steps to take one after the
/// other (each step's rows are where they are at that moment, as `NSTableView` takes them between `beginUpdates` and
/// `endUpdates`): rows that left are removed, rows that stayed but changed place are moved, rows that came are inserted.
struct ListChange: Equatable {
    enum Step: Equatable {
        case remove(Int)
        case move(from: Int, to: Int)
        case insert(Int)
    }
    let steps: [Step]

    init(from old: [String], to new: [String]) {
        var steps: [Step] = []
        let keep = Set(new)
        var current = old
        // Highest first, so the rows still to remove keep their numbers.
        for index in old.indices.reversed() where !keep.contains(old[index]) {
            steps.append(.remove(index))
            current.remove(at: index)
        }
        let present = Set(current)
        let target = new.filter { present.contains($0) }
        for index in target.indices where current[index] != target[index] {
            guard let from = current.firstIndex(of: target[index]) else { continue }
            steps.append(.move(from: from, to: index))
            current.insert(current.remove(at: from), at: index)
        }
        for index in new.indices where index >= current.count || current[index] != new[index] {
            steps.append(.insert(index))
            current.insert(new[index], at: index)
        }
        self.steps = steps
    }

    var isEmpty: Bool { steps.isEmpty }

    /// Plays the steps on the old ids, taking each inserted id from `new` (what the table does to its rows). The result
    /// is `new` when the steps are right; the tests hold it to that.
    func apply(to old: [String], new: [String]) -> [String] {
        var current = old
        for step in steps {
            switch step {
            case .remove(let index): current.remove(at: index)
            case .move(let from, let to): current.insert(current.remove(at: from), at: to)
            case .insert(let index): current.insert(new[index], at: index)
            }
        }
        return current
    }
}

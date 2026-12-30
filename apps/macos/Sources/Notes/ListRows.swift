import CommonplaceCore
import Foundation

enum ListGrouping: String, CaseIterable {
    case date = "Date"
    case binder = "Binder"
    case book = "Book"
    case none = "None"

    /// The name the menu shows. The raw values are what preferences save, so they stay.
    var title: String {
        switch self {
        case .binder: "Section"
        case .book: "Notebook"
        case .date, .none: rawValue
        }
    }

    /// Inside one book, grouping by book would only repeat its title, so the list goes by date. The choice itself
    /// is kept for the places where it applies.
    func effective(inBook: Bool) -> ListGrouping { inBook && self == .book ? .date : self }
}
enum ListSorting: String, CaseIterable {
    case edited = "Last Edited"
    case created = "Created"
    case title = "Title"

    /// The two directions of this order, the usual one first.
    var directions: [String] { self == .title ? ["A to Z", "Z to A"] : ["Newest First", "Oldest First"] }
}

/// What one row shows besides its title.
struct RowDetail: Equatable {
    /// A line of the note's text; nil when there is none that says more than the title.
    var excerpt: String?
    /// The excerpt was a task line: its date and marks, shown after the words in `excerpt`.
    var task: TaskPreview?
    /// The folders, when they tell the reader something the place and heading do not.
    var location: [String] = []
    var date: String?
    /// The date is when the note was created, not when it was last edited.
    var dateIsCreated = false
    /// Marks a pinned note among search results, where no Pinned heading says it.
    var pinMark = false
    /// Set for a sticky, with its paper.
    var sticky: Sticky?
    /// The line naming an untitled sticky, in place of the file's name.
    var title: String?
}

/// When a note was last edited, short: the time today, the day and month this year, the year too before that.
enum NoteDate {
    static func short(_ ms: Int64, now: Date, calendar: Calendar) -> String {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        var style = Date.FormatStyle(
            locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        if calendar.isDate(date, inSameDayAs: now) {
            style = style.hour().minute()
        } else {
            style = style.month(.abbreviated).day()
            if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
        }
        return date.formatted(style)
    }
}

/// A binder or book directly inside the one being browsed.
struct ContainerRow: Equatable, Sendable {
    var path: String
    var name: String
    var isBook: Bool
    /// The notes in it, the folders inside included.
    var count: Int
}

/// One line of the note list: a heading, a binder or book, or a note. The list's state is the model's
/// (`NotesModel.groups`); a table only draws these lines.
enum ListRow: Equatable {
    /// `count` is the notes under it, up to the next heading; `rows` fills it in.
    case heading(id: String, title: String, count: Int = 0)
    case container(ContainerRow)
    case note(NoteHit)
    /// Empty room above the list's first line, so the header does not crowd the first heading. It is part of the scrolling
    /// content (a pinned heading never carries it), and `withLead` is the only place that adds it.
    case lead

    /// What stays the same when the line's words change: the table keeps and moves a row by this.
    var id: String {
        switch self {
        case .heading(let id, _, _): "h-" + id
        case .note(let hit): "n-" + hit.meta.id
        case .container(let row): "c-" + row.path
        case .lead: "lead"
        }
    }

    var isHeading: Bool {
        if case .heading = self { true } else { false }
    }

    /// Only a note or a binder or book can be chosen: a heading and the empty lead room cannot.
    var isSelectable: Bool {
        switch self {
        case .note, .container: true
        case .heading, .lead: false
        }
    }

    var container: ContainerRow? {
        if case .container(let row) = self { row } else { nil }
    }

    var hit: NoteHit? {
        if case .note(let hit) = self { hit } else { nil }
    }

    /// The lines of the list. A search is one flat set, newest first; browsing shows the pinned notes once at the top,
    /// in the order they were pinned, then the rest grouped and sorted as chosen.
    static func rows(
        groups: [NoteGroup], notes: [NoteHit], query: String, now: Date, calendar: Calendar,
        grouping: ListGrouping = .date, sorting: ListSorting = .edited, reversed: Bool = false,
        roles: LibraryRoles = LibraryRoles(), containers: [ContainerRow] = []
    )
        -> [ListRow]
    {
        func ordered(_ hits: [NoteHit], by sorting: ListSorting, reversed: Bool) -> [NoteHit] {
            hits.sorted { a, b in
                if sorting == .title {
                    let order = a.meta.title.localizedStandardCompare(b.meta.title)
                    if order != .orderedSame {
                        return order == (reversed ? .orderedDescending : .orderedAscending)
                    }
                } else {
                    let first = sorting == .created ? a.meta.createdMs : a.meta.modifiedMs
                    let second = sorting == .created ? b.meta.createdMs : b.meta.modifiedMs
                    // A note with no date comes last, whichever way the list runs.
                    if first != second {
                        guard let first else { return false }
                        guard let second else { return true }
                        return reversed ? first < second : first > second
                    }
                }
                return a.meta.path.localizedStandardCompare(b.meta.path) == .orderedAscending
            }
        }
        if !query.isEmpty { return ordered(notes, by: .edited, reversed: false).map(ListRow.note) }
        func sorted(_ hits: [NoteHit]) -> [NoteHit] { ordered(hits, by: sorting, reversed: reversed) }

        var lines: [ListRow] = containers.map(ListRow.container)
        let pinnedGroup = groups.first { $0.kind == .pinned }
        if let group = pinnedGroup {
            lines.append(.heading(id: group.listID, title: group.title(now: now, calendar: calendar)))
            lines += group.notes.map(ListRow.note)
        }
        let pinnedIDs = Set(pinnedGroup?.notes.map(\.meta.id) ?? [])
        let rest = notes.filter { !pinnedIDs.contains($0.meta.id) }

        // Date headings say nothing about an alphabetical list.
        switch grouping == .date && sorting == .title ? .none : grouping {
        case .none:
            if pinnedGroup != nil, !rest.isEmpty { lines.append(.heading(id: "others", title: "Notes")) }
            lines += sorted(rest).map(ListRow.note)
        case .binder:
            let byFolder = Dictionary(grouping: rest) { NoteFolders(path: $0.meta.path).line }
            for folder in byFolder.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
                lines.append(.heading(id: "binder-" + folder, title: folder.isEmpty ? "Loose Notes" : folder))
                lines += sorted(byFolder[folder] ?? []).map(ListRow.note)
            }
        case .book:
            // The nearest folder known as a book; a note outside one keeps its folder line.
            func book(of hit: NoteHit) -> String {
                roles.place(of: NoteFolders(path: hit.meta.path).names)
            }
            let byBook = Dictionary(grouping: rest, by: book)
            for path in byBook.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
                let title = path.isEmpty ? "Loose Notes" : path.split(separator: "/").joined(separator: " › ")
                lines.append(.heading(id: "book-" + path, title: title))
                lines += sorted(byBook[path] ?? []).map(ListRow.note)
            }
        case .date:
            let dated =
                sorting == .created
                ? createdGroups(rest, now: now, calendar: calendar) : groups.filter { $0.kind != .pinned }
            for group in reversed ? dated.reversed() : dated {
                lines.append(.heading(id: group.listID, title: group.title(now: now, calendar: calendar)))
                lines += sorted(group.notes).map(ListRow.note)
            }
            let unknown = sorting == .created ? rest.filter { $0.meta.createdMs == nil } : []
            if !unknown.isEmpty {
                lines.append(.heading(id: "unknown", title: "Date Unknown"))
                lines += sorted(unknown).map(ListRow.note)
            }
        }
        return withCounts(lines)
    }

    /// The lines with the lead room first; an empty list stays empty, so its message has the whole column.
    static func withLead(_ lines: [ListRow]) -> [ListRow] { lines.isEmpty ? [] : [.lead] + lines }

    /// Each heading gets the number of notes under it, up to the next heading.
    private static func withCounts(_ lines: [ListRow]) -> [ListRow] {
        var result = lines
        var open: Int?
        for index in lines.indices {
            switch lines[index] {
            case .heading(let id, let title, _):
                open = index
                result[index] = .heading(id: id, title: title, count: 0)
            case .note:
                if let open, case .heading(let id, let title, let count) = result[open] {
                    result[open] = .heading(id: id, title: title, count: count + 1)
                }
            case .container, .lead: break
            }
        }
        return result
    }

    /// The core's date headings, worked out on when each note was created. Notes with no date are left out.
    private static func createdGroups(_ hits: [NoteHit], now: Date, calendar: Calendar) -> [NoteGroup] {
        var originals: [String: NoteHit] = [:]
        let standIns: [NoteHit] = hits.compactMap { hit in
            guard let created = hit.meta.createdMs else { return nil }
            originals[hit.meta.id] = hit
            var copy = hit
            copy.meta.modifiedMs = created
            return copy
        }
        return groupNotes(
            // The core heads the groups in the order it is given the notes: newest first.
            notes: standIns.sorted { $0.meta.modifiedMs > $1.meta.modifiedMs }, pinned: [],
            nowMs: Int64(now.timeIntervalSince1970 * 1000),
            utcOffsetSeconds: Int64(calendar.timeZone.secondsFromGMT(for: now))
        ).map { group in
            var group = group
            group.notes = group.notes.compactMap { originals[$0.meta.id] }
            return group
        }
    }

    /// The folder whose notes need no location line: the place being browsed, but none when a search goes through every
    /// note, so the notes of that same place name theirs like all the others.
    static func locationScope(place: String, searchesEverywhere: Bool, query: String) -> String {
        searchesEverywhere && !query.isEmpty ? "" : place
    }

    /// What each note row shows, by line id. `scope` is the folder the list is showing ("" for the whole library):
    /// a location the place or the heading above already says is left out.
    static func details(
        _ rows: [ListRow], scope: String, searching: Bool, pinned: Set<String>, showDates: Bool,
        compact: Bool,
        now: Date, calendar: Calendar, sorting: ListSorting = .edited,
        stickies: [String: Sticky] = [:], stickyLines: [String: StickyLines] = [:]
    ) -> [String: RowDetail] {
        var result: [String: RowDetail] = [:]
        forEachNote(rows) { row, hit, heading in
            result[row.id] = detail(
                of: hit, under: heading, scope: scope, searching: searching,
                pinned: pinned.contains(hit.meta.id),
                showDates: showDates, compact: compact, now: now, calendar: calendar, sorting: sorting,
                sticky: stickies[hit.meta.id], stickyLines: stickyLines[hit.meta.id])
        }
        return result
    }

    /// Each note's row, with the id of the heading above it (empty before the first).
    static func forEachNote(_ rows: [ListRow], _ body: (ListRow, NoteHit, String) -> Void) {
        var heading = ""
        for row in rows {
            if case .note(let hit) = row {
                body(row, hit, heading)
            } else if row.isHeading {
                heading = row.id
            }
        }
    }

    /// One note's row. Everything it reads is a parameter, and `RowDetailCache` compares each of them.
    static func detail(
        of hit: NoteHit, under heading: String, scope: String, searching: Bool, pinned: Bool, showDates: Bool,
        compact: Bool, now: Date, calendar: Calendar, sorting: ListSorting, sticky: Sticky?,
        stickyLines: StickyLines?
    ) -> RowDetail {
        var detail = RowDetail()
        var excerpt = MentionWords.shown(hit.preview).trimmingCharacters(in: .whitespacesAndNewlines)
        var title = hit.meta.title
        detail.sticky = sticky
        if detail.sticky != nil, let lines = stickyLines {
            if StickyLines.isUntitled(title) {
                title = lines.first
                detail.title = title
                excerpt = lines.second ?? ""
            } else {
                excerpt = lines.first == StickyLines.empty ? "" : lines.first
            }
        }
        if !compact, !excerpt.isEmpty,
            excerpt.localizedCaseInsensitiveCompare(title) != .orderedSame
        {
            detail.excerpt = excerpt
            // A task shows its words, then a small date and marks: never the markers as written.
            if let task = TaskPreview.read(excerpt, now: now, calendar: calendar) {
                detail.excerpt = task.text
                detail.task = task
            }
        }
        let folders = NoteFolders(path: hit.meta.path)
        let path = folders.names.joined(separator: "/")
        if !folders.isEmpty, path != scope, heading != "h-binder-" + folders.line,
            heading != "h-book-" + path
        {
            detail.location = folders.names
        }
        // A search is by Last Edited whatever the list is sorted by.
        detail.dateIsCreated = sorting == .created && !searching
        if showDates {
            let shown = detail.dateIsCreated ? hit.meta.createdMs : hit.meta.modifiedMs
            detail.date = shown.map { NoteDate.short($0, now: now, calendar: calendar) }
        }
        detail.pinMark = searching && pinned
        return detail
    }
}

/// The rows' details kept between redraws, so a redraw works out only the rows whose inputs changed. Reading a
/// task line and writing a date are slow, and the list is drawn again for nearly every change in the window.
@MainActor final class RowDetailCache {
    /// What every row depends on. A date reads differently only on another day, or under another calendar, which
    /// carries the locale and time zone.
    private struct Shared: Equatable {
        var scope: String
        var searching, showDates, compact: Bool
        var sorting: ListSorting
        var day: Date
        var calendar: Calendar
    }
    private struct Input: Equatable {
        var hit: NoteHit
        var heading: String
        var pinned: Bool
        var sticky: Sticky?
        var stickyLines: StickyLines?
    }
    private var shared: Shared?
    private var kept: [String: (input: Input, detail: RowDetail)] = [:]
    /// How many rows have been worked out, for tests.
    private(set) var worked = 0

    /// The same as `ListRow.details`.
    func details(
        _ rows: [ListRow], scope: String, searching: Bool, pinned: Set<String>, showDates: Bool,
        compact: Bool,
        now: Date, calendar: Calendar, sorting: ListSorting = .edited, stickies: [String: Sticky] = [:],
        stickyLines: [String: StickyLines] = [:]
    ) -> [String: RowDetail] {
        let next = Shared(
            scope: scope, searching: searching, showDates: showDates, compact: compact, sorting: sorting,
            day: calendar.startOfDay(for: now), calendar: calendar)
        if next != shared {
            shared = next
            kept = [:]
        }
        var result: [String: RowDetail] = [:]
        // Only the rows listed now are kept.
        var listed: [String: (input: Input, detail: RowDetail)] = [:]
        ListRow.forEachNote(rows) { row, hit, heading in
            let id = hit.meta.id
            let input = Input(
                hit: hit, heading: heading, pinned: pinned.contains(id), sticky: stickies[id],
                stickyLines: stickyLines[id])
            let detail: RowDetail
            if let old = kept[row.id], old.input == input {
                detail = old.detail
            } else {
                worked += 1
                detail = ListRow.detail(
                    of: hit, under: heading, scope: scope, searching: searching, pinned: input.pinned,
                    showDates: showDates, compact: compact, now: now, calendar: calendar, sorting: sorting,
                    sticky: input.sticky, stickyLines: input.stickyLines)
            }
            listed[row.id] = (input, detail)
            result[row.id] = detail
        }
        kept = listed
        return result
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

extension ListRow {
    /// The binder or book row the list should be on after it changes, if any: on returning to a place, the one left
    /// from; while staying, the one the person is on, unless another note has been opened.
    static func keptContainer(
        returning: Bool, remembered: String?, moved: Bool, openChanged: Bool, selected: String?
    ) -> String? {
        if returning { return remembered }
        return moved || openChanged ? nil : selected
    }
}

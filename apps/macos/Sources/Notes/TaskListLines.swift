import Foundation

/// One line of the Tasks table. A task's line carries what it was drawn from, so what is done from its row acts on that
/// task and its note's tasks as they were then, whatever row has taken its place since.
enum TaskListLine: Equatable {
    /// The room under the header, before macOS 26.
    case lead
    /// `expanded` is nil for a heading that does not collapse.
    case heading(TaskGroup, count: Int, expanded: Bool?)
    case task(Row)
    /// The new task being typed.
    case draft
    case newTask

    struct Row: Equatable {
        var item: NoteTask
        /// Its note's tasks, which Delete checks against.
        var siblings: [NoteTask]
        var overdue: Bool
        /// Dates are worded from today.
        var today: Day

        /// Whether a row showing this has nothing to redraw: what only its note's other tasks changed is not seen.
        func looks(like other: Row?) -> Bool {
            item == other?.item && overdue == other?.overdue && today == other?.today
        }
    }

    var id: String {
        switch self {
        case .lead: "lead"
        case .heading(let group, _, _): "h-" + group.rawValue
        case .task(let row): "t-" + row.item.id
        case .draft: "draft"
        case .newTask: "new"
        }
    }

    var row: Row? { if case .task(let row) = self { row } else { nil } }
    var isHeading: Bool { if case .heading = self { true } else { false } }

    /// The table's lines: the open groups with the new task's row in its own, the button that starts one, then Completed.
    static func lines(
        open: [(group: TaskGroup, tasks: [NoteTask])], done: [NoteTask], expanded: Bool, drafted: TaskGroup?,
        offersNew: Bool, leads: Bool, all: [NoteTask], now: Date, calendar: Calendar
    ) -> [TaskListLine] {
        let inNote = Dictionary(grouping: all, by: \.noteID)
        let today = Day(now, calendar)
        func task(_ item: NoteTask) -> TaskListLine {
            .task(
                Row(
                    item: item, siblings: inNote[item.noteID] ?? [],
                    overdue: TaskGroup(item.task, now: now, calendar: calendar) == .overdue, today: today))
        }
        var lines: [TaskListLine] = leads ? [.lead] : []
        for section in open {
            lines.append(.heading(section.group, count: section.tasks.count, expanded: nil))
            lines += section.tasks.map(task)
            if drafted == section.group { lines.append(.draft) }
        }
        if offersNew { lines.append(.newTask) }
        if !done.isEmpty {
            lines.append(.heading(.completed, count: done.count, expanded: expanded))
            if expanded { lines += done.map(task) }
        }
        return lines
    }
}

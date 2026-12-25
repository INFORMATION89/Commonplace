import Foundation

/// The choices behind the chips of a task, the row being typed and the rows waiting to move. Pure: nothing here writes
/// a note.

extension Day {
    /// The calendar of the chips: the lines stay Gregorian, the weekend and the first day of the week are the person's.
    static func choiceCalendar() -> Calendar {
        var calendar = Day.calendar()
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }
}

enum DueChoice: CaseIterable {
    case today, tomorrow, weekend, nextWeek

    var name: String {
        switch self {
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .weekend: "This Weekend"
        case .nextWeek: "Next Week"
        }
    }

    func day(now: Date, calendar: Calendar) -> Day? {
        let today = Day(now, calendar)
        switch self {
        case .today: return today
        case .tomorrow: return today.adding(days: 1)
        case .weekend:
            return today.date(minutes: 12 * 60, calendar).flatMap { calendar.nextWeekend(startingAfter: $0) }
                .map { Day($0.start, calendar) }
        case .nextWeek:
            return today.date(minutes: 12 * 60, calendar).flatMap {
                calendar.dateInterval(of: .weekOfYear, for: $0)
            }
            .map { Day($0.end, calendar) }
        }
    }

    /// What the Date menu lists. This Weekend is left out when Today or Tomorrow already says it.
    static func offered(now: Date, calendar: Calendar) -> [(choice: DueChoice, day: Day)] {
        let today = Day(now, calendar)
        return allCases.compactMap { choice in
            guard let day = choice.day(now: now, calendar: calendar) else { return nil }
            if choice == .weekend, day == today || day == today.adding(days: 1) { return nil }
            return (choice, day)
        }
    }
}

enum ReminderChoice {
    /// Today, Tomorrow and Next Week at the usual reminder time, leaving out a moment that has gone by.
    static func offered(minutes: Int, now: Date, calendar: Calendar) -> [(name: String, moment: Moment)] {
        [DueChoice.today, .tomorrow, .nextWeek].compactMap { choice in
            guard let day = choice.day(now: now, calendar: calendar),
                let at = day.date(minutes: minutes, calendar), at > now
            else { return nil }
            return (choice.name, Moment(day: day, minutes: minutes))
        }
    }
}

extension Repeat {
    /// The Repeat menu for a task due on `due`. `current` is its rule without an end; one written by hand stays listed.
    static func choices(current: String, due: Day) -> [(rule: String, name: String)] {
        var list: [(rule: String, name: String)] = [
            ("", "Never"), ("every day", "Daily"), ("every week", "Weekly"),
            (monthlyRule(for: due), "Monthly"),
            (yearlyRule(for: due), "Yearly"),
        ]
        // A rule that names its day is still that frequency.
        let frequency: String? =
            switch Repeat(current) {
            case .weeklyOn: "Weekly"
            case .monthly(.some): "Monthly"
            case .leapDay, .annual: "Yearly"
            default: nil
            }
        if let index = list.firstIndex(where: { $0.name == frequency }) { list[index].rule = current }
        if !list.contains(where: { $0.rule == current }) { list.append((current, "As written: \(current)")) }
        return list
    }
}

extension Schedule {
    /// The rule without its last day, or "" for none.
    /// A repeat whose clauses cannot be followed is all rule, so that it is shown as written.
    var rule: String { clauses?.rule ?? repeats ?? "" }
    var until: Day? { clauses?.until }
    /// The day an occurrence moved earlier was first due.
    var movedFrom: Day? { clauses?.movedFrom }
    private var clauses: (rule: String, until: Day?, movedFrom: Day?)? {
        repeats.flatMap { text in
            Repeat.split(text).flatMap { $0.movedFrom == nil || Repeat.follows(text, due: due) ? $0 : nil }
        }
    }

    // The last day is only ever changed by the person: due after it, the task stays open and completing it is final.

    /// Due on another day, keeping the time. No day also takes away the time and the repeat, which need one.
    func due(on day: Day?) -> Schedule {
        var next = self
        next.due = day
        guard let day else {
            (next.dueMinutes, next.repeats) = (nil, nil)
            return next
        }
        if day != due, repeats != nil {
            let spelled = Repeat.respelled(rule, for: day)
            next.repeats = Repeat.joined(spelled, until: until)
        }
        return next
    }

    /// The Date panel's rule once its day moves from `old` to `day`: the rule of this schedule follows the day, and
    /// is as written again on the day it was written for. One the person picked follows the day too.
    func rule(_ shown: String, from old: Day, to day: Day) -> String {
        func followed(_ day: Day) -> String { day == due ? rule : Repeat.respelled(rule, for: day) }
        return shown == rule || shown == followed(old) ? followed(day) : Repeat.respelled(shown, for: day)
    }

    func reminding(_ moment: Moment?) -> Schedule {
        var next = self
        next.reminder = moment
        return next
    }

    /// Repeating by this rule, or not at all for "". A task with no due date is due today from then on.
    func repeating(_ chosen: String, today: Day) -> Schedule {
        var next = self
        guard chosen != rule else { return next }
        guard !chosen.isEmpty else {
            next.repeats = nil
            return next
        }
        let day = due ?? today
        next.due = day
        next.repeats = Repeat.joined(chosen, until: until)
        return next
    }

    /// What the Date panel saves: its own fields from `edited`, the reminder as it was. The panel shows no original
    /// day, so one is kept while the date and the rule stay.
    func takingDate(from edited: Schedule) -> Schedule {
        var next = edited.reminding(reminder)
        if let movedFrom, next.due == due, next.rule == rule {
            next.repeats = Repeat.joined(rule, until: next.until, movedFrom: movedFrom)
        }
        return next
    }
}

/// A task ticked a moment ago, whose row has not moved yet. It is followed by the exact line it left in the note.
struct TaskHold: Equatable {
    var noteID: String
    var number: Int
    /// The line before the tick: the row keeps the place this gives it.
    var before: TaskLine
    var after: String

    /// Nil when completing the task does not tick its box, as for a repeat that moves on: that row moves at once.
    init?(_ item: NoteTask, now: Date, calendar: Calendar) {
        guard !item.task.done, let after = item.task.completion(now: now, calendar: calendar),
            after == item.task.checked(true)
        else { return nil }
        (noteID, number, before, self.after) = (item.noteID, item.task.number, item.task, after)
    }

    /// The line to place each held task by, keyed by the task's id now. A line that has changed again, or that can no
    /// longer be told from its twins, is let go rather than given another task's place.
    static func places(_ holds: [TaskHold], in tasks: [NoteTask]) -> [String: TaskLine] {
        var places: [String: TaskLine] = [:]
        for hold in holds {
            let found = tasks.filter { $0.noteID == hold.noteID && $0.task.line == hold.after }
            let item = found.first { $0.task.number == hold.number } ?? (found.count == 1 ? found.first : nil)
            if let item { places[item.id] = hold.before }
        }
        return places
    }
}

/// A title being typed over a task. A row's id is its line number, so a line added above gives the id to another task:
/// an open title belongs to its rename, which `key` names however far its row moves.
struct TaskRename: Equatable {
    let key = UUID()
    var item: NoteTask
    var typed: String
}

extension [String: TaskRename] {
    /// The row a rename is under now.
    func row(of key: UUID) -> String? { first { $0.value.key == key }?.key }

    /// The renames to show among `rows`: a row takes one only while its line is the one being renamed.
    func shown(in rows: [NoteTask]) -> Self {
        var shown: Self = [:]
        for item in rows where self[item.id]?.item.task.line == item.task.line {
            shown[item.id] = self[item.id]
        }
        return shown
    }
}

extension NoteTask {
    /// This task among `after`, or nil when it cannot be told for certain. `written` is the line the app put in its
    /// place. A line with twins is kept only while every one of them is where it was.
    func followed(from before: [NoteTask], to after: [NoteTask], written: String?) -> NoteTask? {
        func reads(_ other: NoteTask, _ line: String) -> Bool {
            other.noteID == noteID && other.task.line.utf8.elementsEqual(line.utf8)
        }
        if let written, let found = after.first(where: { $0.id == id && reads($0, written) }) { return found }
        let same = after.filter { reads($0, task.line) }
        let was = before.filter { reads($0, task.line) }
        // Once one of two twins is gone, nothing says which is left.
        if same.count == 1, was.count <= 1 { return same[0] }
        guard was.map(\.id) == same.map(\.id) else { return nil }
        return same.first { $0.id == id }
    }
}

enum TaskStep {
    /// The row Up (-1) or Down (1) opens, in the order shown. With none open, Down takes the first and Up the last; the
    /// ends hold.
    static func next(from open: String?, by step: Int, in shown: [String]) -> String? {
        guard let open, let at = shown.firstIndex(of: open) else {
            return step > 0 ? shown.first : shown.last
        }
        return shown[min(max(at + step, 0), shown.count - 1)]
    }
}

/// The task being typed into the list. It lives in the model, so leaving Tasks or closing the window keeps the words.
struct TaskDraft: Equatable {
    /// Which row this is, however its words change.
    let id = UUID()
    var text = ""
    var schedule = Schedule()
    /// The note picked for it; nil is the Tasks note.
    var target: String?

    init(view: TaskView, today: Day, target: String? = nil) {
        switch view {
        case .today: schedule.due = today
        case .upcoming: schedule.due = today.adding(days: 1)
        case .all: break
        }
        self.target = target
    }

    var hasWords: Bool { NewTask.line(text) != nil }
}

extension TaskView {
    /// The list a task due on `day` went to when this one does not hold it.
    func elsewhere(due day: Day?, today: Day) -> TaskView? {
        switch self {
        case .all: nil
        case .today: day.map { $0 > today ? .upcoming : nil } ?? .all
        case .upcoming: day.map { $0 > today ? nil : .today } ?? .all
        }
    }
}

/// The words on a task's date, reminder and repeat buttons, the same in the list and in a note.
enum TaskChipText {
    /// "Today", "Tomorrow", "Yesterday", else "January 15" or the short "Jan 15", with the year when it is another one.
    static func day(
        _ day: Day, short: Bool, today: Day, calendar: Calendar, locale: Locale = .autoupdatingCurrent
    ) -> String {
        if day == today { return "Today" }
        if day == today.adding(days: 1) { return "Tomorrow" }
        if day == today.adding(days: -1) { return "Yesterday" }
        return format(day, minutes: nil, calendar: calendar, locale: locale) {
            $0.setLocalizedDateFormatFromTemplate(
                (short ? "MMMd" : "MMMMd") + (day.year == today.year ? "" : "yyyy"))
        }
    }

    static func time(_ day: Day, minutes: Int, calendar: Calendar, locale: Locale = .autoupdatingCurrent)
        -> String
    {
        format(day, minutes: minutes, calendar: calendar, locale: locale) {
            // Hours and minutes in the system's 12 or 24 hour clock. The short style can carry seconds.
            $0.setLocalizedDateFormatFromTemplate("jmm")
        }
    }

    static func due(
        _ schedule: Schedule, short: Bool, today: Day, calendar: Calendar,
        locale: Locale = .autoupdatingCurrent
    ) -> String? {
        guard let due = schedule.due else { return nil }
        let date = day(due, short: short, today: today, calendar: calendar, locale: locale)
        guard let minutes = schedule.dueMinutes else { return date }
        return "\(date), \(time(due, minutes: minutes, calendar: calendar, locale: locale))"
    }

    /// The time alone when it rings on the day the task is due.
    static func reminder(
        _ schedule: Schedule, short: Bool, today: Day, calendar: Calendar,
        locale: Locale = .autoupdatingCurrent
    ) -> String? {
        guard let moment = schedule.reminder else { return nil }
        let at = time(moment.day, minutes: moment.minutes, calendar: calendar, locale: locale)
        if moment.day == schedule.due { return at }
        return "\(day(moment.day, short: short, today: today, calendar: calendar, locale: locale)), \(at)"
    }

    static func repetition(_ schedule: Schedule, today: Day) -> String? {
        let rule = schedule.rule
        guard !rule.isEmpty else { return nil }
        return Repeat.choices(current: rule, due: schedule.due ?? today).first { $0.rule == rule }?.name
    }

    private static func format(
        _ day: Day, minutes: Int?, calendar: Calendar, locale: Locale, _ style: (DateFormatter) -> Void
    ) -> String {
        let format = DateFormatter()
        format.locale = locale
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        style(format)
        // Noon keeps a date without a time clear of a clock change.
        return format.string(from: day.date(minutes: minutes ?? 12 * 60, calendar) ?? Date())
    }
}

/// What one line of a task's buttons shows in the room it has, given the width of each thing on it.
struct TaskLineFit: Equatable {
    var note = false
    var words = false
    var short = false
    var unset = true

    /// The shrink order. The note's name is shortened on the first step and gone on the second.
    static let order = [
        TaskLineFit(note: true, words: true), TaskLineFit(words: true), TaskLineFit(),
        TaskLineFit(short: true), TaskLineFit(short: true, unset: false),
    ]

    /// Widths in points. A nil set width is an unset button.
    struct Widths {
        var due: Double?
        var dueShort: Double?
        var reminder: Double?
        var repeats: Double?
        /// A button that is only its symbol, the "…" button among them.
        var symbol: Double
        /// The least the note's name is shortened to, or its whole width where that is less.
        var note: Double
        var gap: Double

        /// What the line holds, in order, with each one's width.
        func parts(_ fit: TaskLineFit) -> [(part: Part, width: Double)] {
            var parts: [(Part, Double)] = []
            if let date = fit.short ? dueShort : due {
                parts.append((.due, date))
            } else if fit.unset {
                parts.append((.due, symbol))
            }
            for (part, set) in [(Part.reminder, reminder), (Part.repeats, repeats)] {
                if let set {
                    parts.append((part, fit.words ? set : symbol))
                } else if fit.unset {
                    parts.append((part, symbol))
                }
            }
            parts.append((.more, symbol))
            if fit.note { parts.append((.note, note)) }
            return parts
        }

        func line(_ fit: TaskLineFit) -> Double {
            let parts = parts(fit)
            return parts.reduce(0) { $0 + $1.width } + gap * Double(parts.count - 1)
        }
    }

    enum Part: Equatable { case due, reminder, repeats, more, note }

    static func fitting(_ room: Double, _ widths: Widths) -> TaskLineFit {
        order.first { widths.line($0) <= room } ?? order[order.count - 1]
    }
}

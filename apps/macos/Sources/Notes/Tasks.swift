import Foundation

/// Reading of task lines (CORE_API contract E). Nothing here writes a note.

struct Day: Comparable, Equatable, Hashable {
    var year: Int, month: Int, day: Int
    static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    /// The Gregorian calendar in the person's time zone, whatever calendar the system shows.
    static func calendar(_ zone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }
    init(year: Int, month: Int, day: Int) { (self.year, self.month, self.day) = (year, month, day) }
    init(_ date: Date, _ calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1)
    }
    /// "2026-12-24", and nil for a day that does not exist.
    init?(_ text: some StringProtocol) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), parts[2] >= 1,
              parts[2] <= Day.length(of: parts[1], in: parts[0]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
    static func length(of month: Int, in year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }
    func date(minutes: Int = 0, _ calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: minutes / 60, minute: minutes % 60))
    }
}

struct Moment: Equatable {
    var day: Day
    /// Minutes after midnight, local wall-clock time.
    var minutes: Int
}

enum Repeat: Equatable {
    case daily, weekly, yearly
    /// Yearly on 29 February: the 28th in an ordinary year, and the 29th again in a leap one.
    case leapDay
    /// The day of the month the rule names: nil for none, 0 for the last day.
    case monthly(on: Int?)

    static let leapDayRule = "every February on the 29th"

    /// The rule and its last day, from "every week until 2027-03-01". Nil when that day cannot be read.
    static func split(_ text: String) -> (rule: String, until: Day?)? {
        guard let found = text.wholeMatch(of: /(.+?) until (\d{4}-\d{2}-\d{2})/) else { return (text, nil) }
        return Day(found.2).map { (String(found.1), $0) }
    }

    static func joined(_ rule: String, until: Day?) -> String {
        until.map { "\(rule) until \($0.written)" } ?? rule
    }

    /// The frequency of a rule. Its end, if it has one, is read by `split`.
    init?(_ text: String) {
        guard let text = Repeat.split(text)?.rule else { return nil }
        switch text {
        case "every day": self = .daily
        case "every week": self = .weekly
        case "every year": self = .yearly
        case Repeat.leapDayRule: self = .leapDay
        case "every month": self = .monthly(on: nil)
        case "every month on the last": self = .monthly(on: 0)
        default:
            guard let found = text.wholeMatch(of: /every month on the (\d{1,2})(st|nd|rd|th)/),
                  let day = Int(found.1), (1...31).contains(day) else { return nil }
            self = .monthly(on: day)
        }
    }

    /// The due day after `due`. A month too short for the day uses its last day.
    func next(after due: Day) -> Day {
        var next = due
        switch self {
        case .daily, .weekly:
            let calendar = Day.calendar(TimeZone(identifier: "UTC") ?? .current)
            guard let date = due.date(minutes: 12 * 60, calendar),
                  let later = calendar.date(byAdding: .day, value: self == .daily ? 1 : 7, to: date) else { return due }
            return Day(later, calendar)
        case .monthly(let named):
            next.month += 1
            if next.month > 12 { (next.year, next.month) = (next.year + 1, 1) }
            let wanted = named ?? due.day
            let length = Day.length(of: next.month, in: next.year)
            next.day = wanted == 0 ? length : min(wanted, length)
        case .yearly:
            next.year += 1
            next.day = min(due.day, Day.length(of: next.month, in: next.year))
        case .leapDay:
            if due.month >= 2 { next.year += 1 }
            next.month = 2
            next.day = Day.length(of: 2, in: next.year)
        }
        return next
    }
}

extension StringProtocol {
    /// Whether a task marker is there, also when a variation selector follows it. The editor reads it the same way.
    func marked(_ marker: Unicode.Scalar) -> Bool { unicodeScalars.contains(marker) }
}

struct TaskLine: Equatable {
    /// The line as it is in the note, and which line of the note it is.
    var line: String
    var number: Int
    var done: Bool
    var text: String
    var due: Day?
    /// Minutes after midnight, from "(due 17:00)".
    var dueMinutes: Int?
    var reminder: Moment?
    /// The repeat as written; `Repeat` says whether it is one the app can follow.
    var repeats: String?
    /// The line up to the end of its task text, or nil when its markers cannot be told apart.
    private(set) var head: String?

    /// Whether Tasks lists this line: it carries a due date, a reminder or a repeat, readable or not, or the
    /// `#task` tag (D-119). Any other checkbox stays in its note.
    var listed: Bool {
        due != nil || reminder != nil || repeats != nil || ["📅", "⏰", "🔁"].contains { text.marked($0) }
            || TaskTag.marks(text)
    }

    /// The task's words as Tasks shows them: without a tag at the end.
    var title: String {
        let shown = String(text.replacing(/\s+#task$/, with: ""))
        return shown.isEmpty ? text : shown
    }

    static func minutes(_ text: some StringProtocol) -> Int? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    /// The line with its box set, or nil when it already is.
    func checked(_ done: Bool) -> String? {
        guard done != self.done, let open = line.firstIndex(of: "[") else { return nil }
        var next = line
        let box = next.index(after: open)
        next.replaceSubrange(box...box, with: done ? "x" : " ")
        return next
    }

    init?(_ line: String, number: Int) {
        guard let box = line.wholeMatch(of: /(?:\s*>)*\s*(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s+(.*)/) else { return nil }
        (self.line, self.number, done) = (line, number, box.1 != " ")
        var rest = String(box.2).trimmingCharacters(in: .whitespaces)
        let plain = rest
        let start = String(line[..<box.2.startIndex])
        // Fields are read from the end of the line, as the Tasks plugin does.
        var repeated = false
        var finished = false
        while true {
            if let found = rest.firstMatch(of: /\s*✅\s*\d{4}-\d{2}-\d{2}$/) {
                if finished { repeated = true }
                finished = true
                rest.removeSubrange(found.range)
            } else if let found = rest.firstMatch(of: /\s*🔁\s*([A-Za-z0-9, !-]+)$/) {
                if repeats != nil { repeated = true }
                repeats = found.1.trimmingCharacters(in: .whitespaces)
                rest.removeSubrange(found.range)
            } else if let found = rest.firstMatch(of: /\s*📅\s*(\d{4}-\d{2}-\d{2})$/), let day = Day(found.1) {
                if due != nil { repeated = true }
                due = day
                rest.removeSubrange(found.range)
            } else if let found = rest.firstMatch(of: /\s*⏰\s*(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2})$/),
                      let day = Day(found.1), let time = TaskLine.minutes(found.2) {
                if reminder != nil { repeated = true }
                reminder = Moment(day: day, minutes: time)
                rest.removeSubrange(found.range)
            } else {
                break
            }
        }
        // A marker left over or written twice is not understood: the line is shown as it is.
        if repeated || rest.marked("📅") || rest.marked("⏰") || rest.marked("🔁") {
            (due, reminder, repeats, rest, repeated) = (nil, nil, nil, plain, true)
        } else if due != nil, let found = rest.firstMatch(of: /\s*\(due (\d{2}:\d{2})\)$/),
                  let time = TaskLine.minutes(found.1) {
            dueMinutes = time
            rest.removeSubrange(found.range)
            head = start + rest
        } else {
            head = start + rest
        }
        if repeated { head = nil }
        text = rest
    }

    /// The tasks of a note, leaving out its front matter and fenced code.
    static func all(in note: String) -> [TaskLine] {
        // Swift reads "\r\n" as one character, so the ending is made plain before splitting.
        let lines = note.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var start = 0
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") { start = end + 1 }
        var fence: (mark: Character, length: Int)?
        var found: [TaskLine] = []
        var inList = false
        for number in start..<lines.count {
            let line = lines[number]
            // Quote markers are set aside, so a quoted fence or checkbox reads like any other.
            var inner = Substring(line)
            while let quote = inner.prefixMatch(of: /[ \t]{0,3}> ?/) { inner = inner[quote.range.upperBound...] }
            let trimmed = inner.drop { $0 == " " || $0 == "\t" }
            let run = trimmed.prefix { $0 == trimmed.first }.count
            if let open = fence {
                if trimmed.first == open.mark, run >= open.length, trimmed.dropFirst(run).allSatisfy(\.isWhitespace) {
                    fence = nil
                }
                continue
            }
            if let mark = trimmed.first, mark == "`" || mark == "~", run >= 3,
               mark == "~" || !trimmed.dropFirst(run).contains("`") {
                fence = (mark, run)
                continue
            }
            // Four spaces make code, unless the line belongs to a list above it.
            let indented = inner.hasPrefix("    ") || inner.hasPrefix("\t")
            if !indented, !trimmed.isEmpty { inList = trimmed.prefixMatch(of: /(?:[-*+]|\d+[.)])\s/) != nil }
            if indented, !inList { continue }
            if let task = TaskLine(line, number: number) { found.append(task) }
        }
        return found
    }
}

/// The tag that makes an undated checkbox a task. Only the whole tag counts, and not inside code, a link or a comment.
enum TaskTag {
    static let written = "#task"
    private static let longest = 1000
    static func marks(_ text: String) -> Bool {
        guard text.contains(written) else { return false }
        // The patterns below backtrack; on a very long line only a tag at either end counts.
        guard text.utf8.count <= longest else {
            return text.hasPrefix(written + " ") || text.hasSuffix(" " + written)
        }
        var plain = text
        plain = plain.replacing(/(`+).*?\1/, with: "·")
        plain = plain.replacing(/<!--.*?-->|%%.*?%%/, with: "·")
        plain = plain.replacing(/!?\[\[[^\]]*\]\]/, with: "·")
        plain = plain.replacing(/!?\[(?:[^\[\]]|\[[^\[\]]*\])*\](?:\([^)]*\)|\[[^\]]*\])/, with: "·")
        plain = plain.replacing(/\[[^\[\]]*\]/, with: "·")
        plain = plain.replacing(/\$[^\s$](?:[^$]*[^\s$])?\$/, with: "·")
        plain = plain.replacing(/<[^>\s][^>]*>/, with: "·")
        return plain.firstMatch(of: /(?:^|\s)#task(?=$|\s|[.,;:!?)}"”])/) != nil
    }
}

/// A new task written at the end of a note.
enum NewTask {
    /// The title and file of the note New Task writes to.
    static let noteTitle = "Tasks"
    static var noteFile: String { noteTitle + ".md" }

    /// The line for what was typed. Words that already make it a task get no tag; nil when there are no words.
    static func line(_ typed: String) -> String? {
        let words = typed.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return nil }
        let line = "- [ ] " + words
        return TaskLine(line, number: 0)?.listed == true ? line : line + " " + TaskTag.written
    }

    /// The note with the line added after everything in it, keeping its own line ending. Nil when the line would
    /// not be read as a task there, such as after a code block left open.
    static func appending(_ line: String, to text: String) -> String? {
        guard !leftOpen(text) else { return nil }
        let ending = text.contains("\r\n") ? "\r\n" : "\n"
        let next = text.isEmpty || text.utf8.last == 10 ? text + line + ending : text + ending + line
        let before = TaskLine.all(in: text).count, after = TaskLine.all(in: next)
        return after.count == before + 1 && after.last?.line == line && after.last?.listed == true ? next : nil
    }

    /// Whether a comment, formula or HTML block is still open at the end, where an added line would not show.
    private static func leftOpen(_ text: String) -> Bool {
        let plain = text.replacing(/(?m)^[ \t]*(```+|~~~+)[\s\S]*?^[ \t]*\1.*$/, with: "").replacing(/(`+).*?\1/, with: "")
        func count(_ mark: String) -> Int { plain.components(separatedBy: mark).count - 1 }
        if let open = plain.range(of: "<!--", options: .backwards),
           plain.range(of: "-->", range: open.upperBound..<plain.endIndex) == nil { return true }
        if count("%%") % 2 == 1 || count("$$") % 2 == 1 { return true }
        return ["div", "details", "pre", "script", "style", "textarea"].contains {
            count("<\($0)>") + count("<\($0) ") > count("</\($0)>")
        }
    }
}

/// A task with the note it is in.
struct NoteTask: Identifiable, Equatable {
    var noteID: String
    var title: String
    var path: String
    var task: TaskLine
    var id: String { "\(noteID):\(task.number)" }
    /// A task with a completion date is changed only in its note. So is a repeating one the app cannot move on.
    func canCheck(now: Date = Date(), calendar: Calendar = Day.calendar()) -> Bool {
        if task.line.marked("✅") { return false }
        if !task.line.marked("🔁") { return true }
        return task.advanced(now: now, calendar: calendar) != nil
    }
    var location: String {
        let folders = NoteFolders(path: path)
        return folders.isEmpty ? title : "\(title) · \(folders.names.joined(separator: " › "))"
    }
}

enum TaskGroup: String, CaseIterable {
    case overdue = "Overdue", today = "Today", upcoming = "Upcoming", noDeadline = "No Deadline", completed = "Completed"

    /// A date alone is due through the whole day; with a time, until that time.
    init(_ task: TaskLine, now: Date, calendar: Calendar) {
        if task.done { self = .completed; return }
        guard let due = task.due else { self = .noDeadline; return }
        let today = Day(now, calendar)
        if due < today { self = .overdue } else if due > today { self = .upcoming }
        else if let time = task.dueMinutes, let at = due.date(minutes: time, calendar), at < now { self = .overdue }
        else { self = .today }
    }

    /// The groups that hold something, in order, each sorted by deadline. A task appears once.
    static func sections(
        _ tasks: [NoteTask], query: String = "", completed: Bool, pastReminders: Bool, now: Date, calendar: Calendar
    ) -> [(group: TaskGroup, tasks: [NoteTask])] {
        let shown = tasks.filter { item in
            if !item.task.listed { return false }
            if !query.isEmpty, !item.task.text.localizedStandardContains(query),
               !item.title.localizedStandardContains(query) { return false }
            if !pastReminders { return completed || !item.task.done }
            guard !item.task.done, let reminder = item.task.reminder,
                  let at = reminder.day.date(minutes: reminder.minutes, calendar) else { return false }
            return at < now
        }
        let grouped = Dictionary(grouping: shown) { TaskGroup($0.task, now: now, calendar: calendar) }
        return allCases.compactMap { group in
            guard let items = grouped[group] else { return nil }
            let far = Day(year: .max, month: 12, day: 31)
            return (group, items.sorted {
                ($0.task.due ?? far, $0.task.dueMinutes ?? 24 * 60, $0.title, $0.task.number)
                    < ($1.task.due ?? far, $1.task.dueMinutes ?? 24 * 60, $1.title, $1.task.number)
            })
        }
    }
}

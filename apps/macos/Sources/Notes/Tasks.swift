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
            parts[2] <= Day.length(of: parts[1], in: parts[0])
        else { return nil }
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
        calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: minutes / 60, minute: minutes % 60)
        )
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
    /// Weekly on a named day, counted as the calendar counts: 1 is Sunday.
    case weeklyOn(Int)
    /// Yearly on a named day; 29 February is `leapDay`.
    case annual(month: Int, day: Int)

    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
        "November", "December",
    ]

    static let leapDayRule = "every February on the 29th"

    /// The rule, its last day, and the day an occurrence moved earlier was first due, from
    /// "every week until 2027-03-01, moved from 2027-01-04". Nil when one of those days cannot be read.
    static func split(_ text: String) -> (rule: String, until: Day?, movedFrom: Day?)? {
        let clauses = /(.+?)(?: until (\d{4}-\d{2}-\d{2}))?(?:, moved from (\d{4}-\d{2}-\d{2}))?/
        guard let found = text.wholeMatch(of: clauses) else { return (text, nil, nil) }
        let until = found.2.flatMap { Day($0) }
        let movedFrom = found.3.flatMap { Day($0) }
        guard (found.2 == nil) == (until == nil), (found.3 == nil) == (movedFrom == nil) else { return nil }
        // The original day is written last: anywhere else the whole text is left as written.
        guard !found.1.contains("moved from") else { return nil }
        return (String(found.1), until, movedFrom)
    }

    static func joined(_ rule: String, until: Day?, movedFrom: Day? = nil) -> String {
        rule + (until.map { " until \($0.written)" } ?? "")
            + (movedFrom.map { ", moved from \($0.written)" } ?? "")
    }

    /// Whether a task due on `due` can follow this. An original day that is not after it makes no sense.
    static func follows(_ text: String, due: Day?) -> Bool {
        guard Repeat(text) != nil, let parts = split(text) else { return false }
        guard let movedFrom = parts.movedFrom else { return true }
        return due.map { $0 < movedFrom } ?? false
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
            if let found = text.wholeMatch(of: /every week on ([A-Z][a-z]+)/) {
                guard let index = Repeat.weekdays.firstIndex(of: String(found.1)) else { return nil }
                self = .weeklyOn(index + 1)
            } else if let found = text.wholeMatch(of: /every month on the (\d{1,2})(st|nd|rd|th)/) {
                guard let day = Int(found.1), (1...31).contains(day) else { return nil }
                self = .monthly(on: day)
            } else if let found = text.wholeMatch(of: /every ([A-Z][a-z]+) on the (\d{1,2})(st|nd|rd|th)/) {
                // A day the month never has is not a rule; 2028 is a leap year.
                guard let index = Repeat.months.firstIndex(of: String(found.1)), let day = Int(found.2),
                    day >= 1, day <= Day.length(of: index + 1, in: 2028)
                else { return nil }
                self = .annual(month: index + 1, day: day)
            } else {
                return nil
            }
        }
    }

    /// The day of the week, 1 for Sunday.
    static func weekday(of day: Day) -> Int {
        let calendar = Day.calendar(TimeZone(identifier: "UTC") ?? .current)
        return day.date(minutes: 12 * 60, calendar).map { calendar.component(.weekday, from: $0) } ?? 1
    }

    /// The due day after `due`, which need not be a day the rule names. A month too short for the day uses its
    /// last day.
    func next(after due: Day) -> Day {
        switch self {
        case .daily: return due.adding(days: 1)
        case .weekly: return due.adding(days: 7)
        case .weeklyOn(let named): return due.adding(days: (named - Repeat.weekday(of: due) + 6) % 7 + 1)
        case .monthly(let named):
            func day(_ year: Int, _ month: Int) -> Day {
                let wanted = named ?? due.day
                let length = Day.length(of: month, in: year)
                return Day(year: year, month: month, day: wanted == 0 ? length : min(wanted, length))
            }
            // A named day still to come this month is the next one; a date moved earlier meets it again.
            if named != nil, day(due.year, due.month) > due { return day(due.year, due.month) }
            return due.month == 12 ? day(due.year + 1, 1) : day(due.year, due.month + 1)
        case .yearly:
            return Day(
                year: due.year + 1, month: due.month,
                day: min(due.day, Day.length(of: due.month, in: due.year + 1)))
        case .leapDay: return Repeat.annual(month: 2, day: 29).next(after: due)
        case .annual(let month, let named):
            func day(_ year: Int) -> Day {
                Day(year: year, month: month, day: min(named, Day.length(of: month, in: year)))
            }
            return day(due.year) > due ? day(due.year) : day(due.year + 1)
        }
    }
}

extension StringProtocol {
    /// Whether a task marker is there, also when a variation selector follows it. The editor reads it the same way.
    func marked(_ marker: Unicode.Scalar) -> Bool { unicodeScalars.contains(marker) }
}

struct TaskLine: Equatable {
    /// The line as it is in the note, and which line of the note it is.
    private(set) var line: String
    var number: Int
    var done: Bool
    private(set) var text: String
    private(set) var due: Day?
    /// Minutes after midnight, from "(due 17:00)".
    var dueMinutes: Int?
    private(set) var reminder: Moment?
    /// The repeat as written; `Repeat` says whether it is one the app can follow.
    private(set) var repeats: String?
    /// The line up to the end of its task text, or nil when its markers cannot be told apart.
    private(set) var head: String?

    /// Whether Tasks lists this line: it carries a due date, a reminder or a repeat, readable or not, or the
    /// `#task` tag (D-119). Any other checkbox stays in its note.
    /// Worked out once: Tasks asks for it on every draw of its list, and the tag's patterns are slow.
    private(set) var listed = false

    /// The task's words as Tasks shows them: without a tag at the end.
    var title: String {
        let shown = String(text.replacing(/\s+#task$/, with: ""))
        return MentionWords.shown(shown.isEmpty ? text : shown)
    }

    /// The words a rename shows and changes. A mention reads as its words.
    var editableTitle: String { MentionWords.shown(titleSource) }

    /// The same words as the file has them: the title without a block id, which stays where it is.
    private var titleSource: String {
        String(text.replacing(/\s+\^[\w-]+$/, with: "").replacing(/\s+#task$/, with: ""))
    }

    /// The line with only its words changed: the box, indentation, tag, dates, reminder, repeat and block id stay
    /// byte for byte. Nil when the line cannot be told apart, or the new words would not be read back as words.
    func renamed(to typed: String) -> String? {
        guard let head else { return nil }
        let old = titleSource
        let plain = typed.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(
            in: .whitespaces)
        let words = MentionWords.restored(plain, from: old)
        guard !words.isEmpty, !old.isEmpty, !["📅", "⏰", "🔁", "✅"].contains(where: { words.marked($0) }) else {
            return nil
        }
        let start = head.utf8.count - text.utf8.count
        guard start >= 0, line.utf8.dropFirst(start).starts(with: old.utf8) else { return nil }
        let next =
            String(decoding: line.utf8.prefix(start), as: UTF8.self) + words
            + String(decoding: line.utf8.dropFirst(start + old.utf8.count), as: UTF8.self)
        guard let read = TaskLine(next, number: number), read.head != nil,
            read.titleSource.utf8.elementsEqual(words.utf8),
            read.done == done, read.due == due, read.dueMinutes == dueMinutes, read.reminder == reminder,
            read.repeats == repeats, read.listed == listed
        else { return nil }
        return next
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
        guard let box = line.wholeMatch(of: /(?:\s*>)*\s*(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s+(.*)/) else {
            return nil
        }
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
                let day = Day(found.1), let time = TaskLine.minutes(found.2)
            {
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
            let time = TaskLine.minutes(found.1)
        {
            dueMinutes = time
            rest.removeSubrange(found.range)
            head = start + rest
        } else {
            head = start + rest
        }
        if repeated { head = nil }
        text = rest
        listed =
            due != nil || reminder != nil || repeats != nil || ["📅", "⏰", "🔁"].contains { text.marked($0) }
            || TaskTag.marks(text)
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
            while let quote = inner.prefixMatch(of: /[ \t]{0,3}> ?/) {
                inner = inner[quote.range.upperBound...]
            }
            let trimmed = inner.drop { $0 == " " || $0 == "\t" }
            let run = trimmed.prefix { $0 == trimmed.first }.count
            if let open = fence {
                if trimmed.first == open.mark, run >= open.length,
                    trimmed.dropFirst(run).allSatisfy(\.isWhitespace)
                {
                    fence = nil
                }
                continue
            }
            if let mark = trimmed.first, mark == "`" || mark == "~", run >= 3,
                mark == "~" || !trimmed.dropFirst(run).contains("`")
            {
                fence = (mark, run)
                continue
            }
            // Four spaces make code, unless the line belongs to a list above it.
            let indented = inner.hasPrefix("    ") || inner.hasPrefix("\t")
            if !indented, !trimmed.isEmpty { inList = trimmed.prefixMatch(of: /(?:[-*+]|\d+[.)])\s/) != nil }
            if indented, !inList { continue }
            // Only a line with a "[" can hold a box; the pattern is slow on every other line.
            if line.utf8.contains(UInt8(ascii: "[")), let task = TaskLine(line, number: number) {
                found.append(task)
            }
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
        plain = CodeSpans.removed(from: plain)
        plain = plain.replacing(/<!--.*?-->|%%.*?%%/, with: "·")
        plain = plain.replacing(/!?\[\[[^\]]*\]\]/, with: "·")
        plain = plain.replacing(/!?\[(?:[^\[\]]|\[[^\[\]]*\])*\](?:\([^)]*\)|\[[^\]]*\])/, with: "·")
        plain = plain.replacing(/\[[^\[\]]*\]/, with: "·")
        // A "$" before a digit is money, not the end of a formula.
        plain = plain.replacing(/\$[^\s$](?:[^$]*[^\s$])?\$(?!\d)/, with: "·")
        plain = plain.replacing(/<[^>\s][^>]*>/, with: " ")
        // Marks that close bold, italic, strikethrough, highlight or a quotation may follow the tag.
        return plain.firstMatch(of: /(?:^|\s)#task(?=$|\s|[.,;:!?)}"”…*~=]|['’](?![\p{L}\p{N}]))/) != nil
    }
}

/// A new task written at the end of a note.
enum NewTask {
    /// The title and file of the note New Task writes to.
    static let noteTitle = "Tasks"
    static var noteFile: String { noteTitle + ".md" }

    /// Whether a file, folder or link in `folder` has this name in any case.
    static func isTaken(_ name: String, in folder: URL) -> Bool {
        let names =
            (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// The line for what was typed. Words that already make it a task get no tag; nil when there are no words.
    static func line(_ typed: String) -> String? {
        let words = typed.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(
            in: .whitespaces)
        guard !words.isEmpty else { return nil }
        let line = "- [ ] " + words
        return TaskLine(line, number: 0)?.listed == true ? line : line + " " + TaskTag.written
    }

    /// The line with dates, or the plain line when there are none. A dated task needs no tag. Nil when there are no
    /// words, or the words hold markers that would be mixed up with the chosen dates.
    static func line(_ typed: String, _ schedule: Schedule) -> String? {
        guard schedule != Schedule() else { return line(typed) }
        let words = typed.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(
            in: .whitespaces)
        guard !words.isEmpty, let bare = TaskLine("- [ ] " + words, number: 0), bare.due == nil,
            bare.reminder == nil,
            bare.repeats == nil, bare.text == words
        else { return nil }
        return bare.line(with: schedule)
    }

    /// The note with one task line replaced and every other byte kept. The line must be where it was read and be the
    /// only one that reads so. Nil when it is not, or when the change would alter how anything else is read.
    static func replacing(_ old: String, at number: Int, with new: String, in text: String) -> String? {
        var lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map {
            String($0)
        }
        func body(_ line: String) -> String {
            line.unicodeScalars.last == "\r" ? String(line.unicodeScalars.dropLast()) : line
        }
        guard !new.unicodeScalars.contains(where: CharacterSet.newlines.contains),
            lines.indices.contains(number),
            body(lines[number]).utf8.elementsEqual(old.utf8),
            lines.filter({ body($0).utf8.elementsEqual(old.utf8) }).count == 1
        else { return nil }
        let before = TaskLine.all(in: text)
        guard before.contains(where: { $0.number == number }) else { return nil }
        lines[number] = new + (lines[number].unicodeScalars.last == "\r" ? "\r" : "")
        let next = lines.joined(separator: "\n")
        let after = TaskLine.all(in: next)
        guard leftOpen(next) == leftOpen(text), after.count == before.count,
            zip(before, after).allSatisfy({
                $0.number == number ? $1.line.utf8.elementsEqual(new.utf8) : $0 == $1
            })
        else { return nil }
        return next
    }

    /// The note without one task line and the lines indented under it, every other byte kept. The line must be at
    /// `number` and read as it did. Nil when it is not there, or when taking it out would change how anything else
    /// is read.
    static func removing(_ old: String, at number: Int, from text: String) -> TaskRemoval? {
        var lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map {
            String($0)
        }
        // Each line keeps its newline, so what is left and what is taken are exact pieces of the note.
        for index in lines.indices.dropLast() { lines[index] += "\n" }
        func body(_ line: String) -> String {
            var scalars = Substring(line).unicodeScalars
            while scalars.last == "\n" || scalars.last == "\r" { scalars.removeLast() }
            return String(Substring(scalars))
        }
        let before = TaskLine.all(in: text)
        guard lines.indices.contains(number), body(lines[number]).utf8.elementsEqual(old.utf8),
            before.contains(where: { $0.number == number })
        else { return nil }
        // What is indented further than the task, inside the same quotation, is part of it.
        let base = indentation(body(lines[number]))
        var end = number + 1
        var nested = 0
        for index in lines.indices.dropFirst(number + 1) {
            let line = body(lines[index])
            let inner = indentation(line)
            if inner.blank && inner.quotes == base.quotes { continue }
            guard inner.quotes == base.quotes, inner.columns > base.columns else { break }
            end = index + 1
            nested += 1
        }
        let removed = lines[number..<end].joined()
        let next = (lines[..<number] + lines[end...]).joined()
        let after = TaskLine.all(in: next)
        let kept = before.filter { $0.number < number || $0.number >= end }
        guard leftOpen(next) == leftOpen(text), after.count == kept.count,
            zip(kept, after).allSatisfy({ $0.line.utf8.elementsEqual($1.line.utf8) })
        else { return nil }
        return TaskRemoval(
            text: next, removed: removed, offset: lines[..<number].reduce(0) { $0 + $1.utf8.count },
            number: number, lines: end - number, nested: nested)
    }

    /// The quotation depth of a line and the columns of space after it, a tab reaching the next fourth column.
    private static func indentation(_ line: String) -> (quotes: Int, columns: Int, blank: Bool) {
        var rest = Substring(line)
        var quotes = 0
        while let quote = rest.prefixMatch(of: /[ \t]{0,3}> ?/) {
            rest = rest[quote.range.upperBound...]
            quotes += 1
        }
        var columns = 0
        for character in rest {
            if character == " " {
                columns += 1
            } else if character == "\t" {
                columns += 4 - columns % 4
            } else {
                return (quotes, columns, false)
            }
        }
        return (quotes, columns, true)
    }

    /// The note with the line added after everything in it, keeping its own line ending. Nil when the line would
    /// not be read as a task there, such as after a code block left open.
    static func appending(_ line: String, to text: String) -> String? {
        guard !leftOpen(text) else { return nil }
        let ending = text.contains("\r\n") ? "\r\n" : "\n"
        let next = text.isEmpty || text.utf8.last == 10 ? text + line + ending : text + ending + line
        let before = TaskLine.all(in: text).count
        let after = TaskLine.all(in: next)
        return after.count == before + 1 && after.last?.line == line && after.last?.listed == true
            ? next : nil
    }

    private static let blocks =
        "address|article|aside|blockquote|center|details|dialog|div|dl|fieldset|figure|footer|form|header|main|menu|nav|ol|pre|script|section|style|table|textarea|ul"

    /// Whether a comment, formula or HTML block is still open at the end, where an added line would not show.
    /// Front matter and indented code are left out, quoted or not, and so is fenced code unless counted.
    fileprivate static func leftOpen(_ text: String, countingFences: Bool = false) -> Bool {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var start = 0
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") { start = end + 1 }
        let opening = try? Regex("<(?:\(blocks))(?=[\\s>]|$)").ignoresCase()
        let closing = try? Regex("</(?:\(blocks))\\s*>").ignoresCase()
        guard let opening, let closing else { return false }
        var fence: (mark: Character, length: Int)?
        var comment = false
        var formula = false
        var hidden = false
        var inList = false
        var depth = 0
        for line in lines[start...] {
            var inner = Substring(line)
            while let quote = inner.prefixMatch(of: /[ \t]{0,3}> ?/) {
                inner = inner[quote.range.upperBound...]
            }
            let trimmed = inner.drop { $0 == " " || $0 == "\t" }
            let run = trimmed.prefix { $0 == trimmed.first }.count
            if let open = fence {
                if trimmed.first == open.mark, run >= open.length,
                    trimmed.dropFirst(run).allSatisfy(\.isWhitespace)
                {
                    fence = nil
                }
                continue
            }
            let open = comment || formula || hidden || depth > 0
            if !comment, let mark = trimmed.first, mark == "`" || mark == "~", run >= 3,
                mark == "~" || !trimmed.dropFirst(run).contains("`")
            {
                fence = (mark, run)
                continue
            }
            let indented = inner.hasPrefix("    ") || inner.hasPrefix("\t")
            if !indented, !trimmed.isEmpty { inList = trimmed.prefixMatch(of: /(?:[-*+]|\d+[.)])\s/) != nil }
            if indented, !inList, !open { continue }
            // What is left of the line outside code spans and HTML comments.
            var rest = Substring(CodeSpans.removed(from: String(trimmed)))
            var shown = ""
            while !rest.isEmpty {
                if let found = rest.range(of: comment ? "-->" : "<!--") {
                    if !comment { shown += rest[..<found.lowerBound] }
                    comment.toggle()
                    rest = rest[found.upperBound...]
                } else {
                    if !comment { shown += rest }
                    break
                }
            }
            // A formula or Obsidian comment opens at the start of a line and closes anywhere. "$$$" is neither.
            for (mark, isOpen) in [("$$", \Blocks.formula), ("%%", \Blocks.hidden)] {
                var state = Blocks(formula: formula, hidden: hidden)
                let starts = shown.hasPrefix(mark) && !shown.hasPrefix(mark + String(mark.prefix(1)))
                if state[keyPath: isOpen] || starts, (shown.components(separatedBy: mark).count - 1) % 2 == 1
                {
                    state[keyPath: isOpen].toggle()
                }
                (formula, hidden) = (state.formula, state.hidden)
            }
            // Tags count on a line that starts an HTML block and on those inside it, not where prose names one.
            if !formula, !hidden, depth > 0 || shown.prefixMatch(of: opening) != nil {
                depth = max(0, depth + shown.matches(of: opening).count - shown.matches(of: closing).count)
            }
        }
        return comment || formula || hidden || depth > 0 || (countingFences && fence != nil)
    }

    private struct Blocks {
        var formula: Bool
        var hidden: Bool
    }
}

/// Inline code, found in one pass however many backticks a line holds.
private enum CodeSpans {
    /// The line with each span of code replaced by a dot. A run of backticks closes at the next run of its length.
    static func removed(from line: String) -> String {
        guard line.contains("`") else { return line }
        let characters = Array(line)
        var runs: [(start: Int, length: Int)] = []
        var index = 0
        while index < characters.count {
            guard characters[index] == "`" else {
                index += 1
                continue
            }
            var end = index
            while end < characters.count, characters[end] == "`" { end += 1 }
            runs.append((index, end - index))
            index = end
        }
        var closing: [Int: Int] = [:]
        var next: [Int?] = Array(repeating: nil, count: runs.count)
        for run in runs.indices.reversed() {
            next[run] = closing[runs[run].length]
            closing[runs[run].length] = run
        }
        var result = ""
        var copied = 0
        var run = 0
        while run < runs.count {
            guard let close = next[run] else {
                run += 1
                continue
            }
            result += String(characters[copied..<runs[run].start]) + "·"
            copied = runs[close].start + runs[close].length
            run = close + 1
        }
        return result + String(characters[copied...])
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

/// A task taken out of a note, with what it takes to put it back.
struct TaskRemoval: Equatable {
    /// The note without it.
    var text: String
    /// The exact text taken out, and the byte it started at.
    var removed: String
    var offset: Int
    /// The first line taken out and how many, of which `nested` were written under the task.
    var number: Int
    var lines: Int
    var nested: Int

    /// The removal once `written` reached the file: the core may have added the note's `id:` line above the task.
    func saved(as written: String) -> TaskRemoval {
        let now = Array(written.utf8)
        let tail = Array(text.utf8)[offset...]
        guard now.count >= tail.count, now[(now.count - tail.count)...].elementsEqual(tail) else {
            return self
        }
        var saved = self
        saved.text = written
        saved.offset = now.count - tail.count
        return saved
    }

    /// The note as it is now with the text back where it was. Nil when the note changed there: the lines that
    /// were before and after it must still meet, with everything on one side of them as it was. Blank lines alone
    /// are too little to know a place by, so the other side is matched as far as its nearest line with something on
    /// it. With nothing after the text, everything before it must be as it was. The place must be as open or closed
    /// (code block, comment) as it was, and the line must read as the same task again.
    func restored(in current: String) -> String? {
        let now = Array(current.utf8)
        let was = Array(text.utf8)
        let head = was[..<offset]
        let tail = was[offset...]
        let at: Int
        if tail.isEmpty {
            // A line with no newline of its own would run into anything written since.
            guard now.starts(with: head), removed.utf8.last == 10 || now.count == head.count else {
                return nil
            }
            at = head.count
        } else if now.starts(with: head), Self.follows(tail, in: now[head.count...]) {
            at = head.count
        } else if now.count >= tail.count, now[(now.count - tail.count)...].elementsEqual(tail),
            Self.precedes(head, in: now[..<(now.count - tail.count)])
        {
            at = now.count - tail.count
        } else {
            return nil
        }
        func open(_ bytes: ArraySlice<UInt8>) -> Bool {
            NewTask.leftOpen(String(decoding: bytes, as: UTF8.self), countingFences: true)
        }
        guard open(now[..<at]) == open(head) else { return nil }
        let next = String(decoding: now[..<at] + Array(removed.utf8) + now[at...], as: UTF8.self)
        var line = removed.unicodeScalars.prefix { $0 != "\n" }
        if line.last == "\r" { line.removeLast() }
        // Taking it out again must give back exactly this: not inside code or a comment, with nothing new under it.
        guard let back = NewTask.removing(String(line), at: now[..<at].filter { $0 == 10 }.count, from: next),
            back.removed.utf8.elementsEqual(removed.utf8), back.text.utf8.elementsEqual(current.utf8)
        else { return nil }
        return next
    }

    /// The lines of some bytes, each with its newline.
    private static func pieces(_ bytes: ArraySlice<UInt8>) -> [ArraySlice<UInt8>] {
        var lines: [ArraySlice<UInt8>] = []
        var start = bytes.startIndex
        while start < bytes.endIndex {
            let end = bytes[start...].firstIndex(of: 10).map { $0 + 1 } ?? bytes.endIndex
            lines.append(bytes[start..<end])
            start = end
        }
        return lines
    }

    private static func isBlank(_ line: ArraySlice<UInt8>) -> Bool {
        line.allSatisfy { [9, 10, 13, 32].contains($0) }
    }

    /// Whether `now` goes on as `tail` did, up to its first line with something on it. A `tail` of blank lines must
    /// be all that is left.
    private static func follows(_ tail: ArraySlice<UInt8>, in now: ArraySlice<UInt8>) -> Bool {
        let was = pieces(tail)
        guard let anchor = was.firstIndex(where: { !isBlank($0) }) else { return now.elementsEqual(tail) }
        let lines = pieces(now)
        return lines.count > anchor && zip(was[...anchor], lines).allSatisfy { $0.elementsEqual($1) }
    }

    /// Whether `now` ends as `head` did, from its last line with something on it. A `head` of blank lines, after any
    /// front matter, must be all there is.
    private static func precedes(_ head: ArraySlice<UInt8>, in now: ArraySlice<UInt8>) -> Bool {
        let was = pieces(head)
        func fence(_ line: ArraySlice<UInt8>) -> Bool {
            line.filter { $0 != 10 && $0 != 13 }.elementsEqual("---".utf8)
        }
        var body = 0
        if let first = was.first, fence(first), let end = was.dropFirst().firstIndex(where: fence) {
            body = end + 1
        }
        guard let anchor = was[body...].lastIndex(where: { !isBlank($0) }) else {
            return now.elementsEqual(head)
        }
        let lines = pieces(now)
        let ending = was[anchor...]
        return lines.count >= ending.count
            && zip(ending, lines.suffix(ending.count)).allSatisfy { $0.elementsEqual($1) }
    }
}

/// What the tasks of a group are put in order by.
enum TaskSorting: String, CaseIterable {
    case due = "Due Date"
    case title = "Title"
    case note = "Note"
    /// The two directions, the usual one first.
    var directions: [String] {
        switch self {
        case .due: ["Earliest First", "Latest First"]
        case .title, .note: ["A to Z", "Z to A"]
        }
    }
}

struct TaskOrder: Equatable {
    var sorting = TaskSorting.due
    var reversed = false

    /// Undated tasks stay last by due date, whichever way round. Ties go by date, note and place in the note.
    func precedes(_ first: NoteTask, _ second: NoteTask) -> Bool {
        func words(_ one: String, _ other: String) -> ComparisonResult { one.localizedStandardCompare(other) }
        var chosen = ComparisonResult.orderedSame
        switch sorting {
        case .due:
            let (one, other) = (first.task.due, second.task.due)
            if (one == nil) != (other == nil) { return one != nil }
            if let one, let other, one != other {
                chosen = one < other ? .orderedAscending : .orderedDescending
            } else if first.task.dueMinutes != second.task.dueMinutes {
                chosen =
                    (first.task.dueMinutes ?? 24 * 60) < (second.task.dueMinutes ?? 24 * 60)
                    ? .orderedAscending : .orderedDescending
            }
        case .title: chosen = words(first.task.title, second.task.title)
        case .note: chosen = words(first.title, second.title)
        }
        if chosen != .orderedSame { return (chosen == .orderedAscending) != reversed }
        let far = Day(year: .max, month: 12, day: 31)
        return (first.task.due ?? far, first.task.dueMinutes ?? 24 * 60, first.title, first.task.number)
            < (second.task.due ?? far, second.task.dueMinutes ?? 24 * 60, second.title, second.task.number)
    }
}

/// The three lists of Tasks.
enum TaskView: String, CaseIterable {
    case today = "Today"
    case upcoming = "Upcoming"
    case all = "All"

    /// Today holds what is due today or earlier and still open, Upcoming what is due later, and All every task (undated
    /// ones under No Deadline). A completed task shows in Today only when it was due today.
    func holds(_ item: NoteTask, today: Day) -> Bool {
        switch self {
        case .all: true
        case .today: item.task.due.map { item.task.done ? $0 == today : !($0 > today) } ?? false
        case .upcoming: item.task.due.map { $0 > today } ?? false
        }
    }
}

enum TaskGroup: String, CaseIterable {
    case overdue = "Overdue"
    case today = "Today"
    case upcoming = "Upcoming"
    case noDeadline = "No Deadline"
    case completed = "Completed"

    /// A date alone is due through the whole day; with a time, until that time.
    init(_ task: TaskLine, now: Date, calendar: Calendar) {
        if task.done {
            self = .completed
            return
        }
        self.init(due: task.due, minutes: task.dueMinutes, now: now, calendar: calendar)
    }

    /// The group of an open task due then.
    init(due: Day?, minutes: Int?, now: Date, calendar: Calendar) {
        guard let due else {
            self = .noDeadline
            return
        }
        let today = Day(now, calendar)
        if due < today {
            self = .overdue
        } else if due > today {
            self = .upcoming
        } else if let time = minutes, let at = due.date(minutes: time, calendar), at < now {
            self = .overdue
        } else {
            self = .today
        }
    }

    /// The open groups with room for the new task's row in the one its date belongs to.
    static func adding(
        _ group: TaskGroup?, to sections: [(group: TaskGroup, tasks: [NoteTask])]
    ) -> [(group: TaskGroup, tasks: [NoteTask])] {
        guard let group, !sections.contains(where: { $0.group == group }) else { return sections }
        return allCases.compactMap { each in each == group ? (each, []) : sections.first { $0.group == each }
        }
    }

    /// The groups that hold something, in order, each sorted as chosen. A task appears once.
    static func sections(
        _ tasks: [NoteTask], view: TaskView = .all, query: String = "",
        pastReminders: Bool, holds: [TaskHold] = [], order: TaskOrder = TaskOrder(), now: Date,
        calendar: Calendar
    ) -> [(group: TaskGroup, tasks: [NoteTask])] {
        let today = Day(now, calendar)
        // A row still waiting to move is filtered, grouped and sorted as it was before its tick.
        let held = TaskHold.places(holds, in: tasks)
        func placed(_ item: NoteTask) -> NoteTask {
            var item = item
            if let line = held[item.id] { item.task = line }
            return item
        }
        let shown = tasks.filter { real in
            let item = placed(real)
            if !item.task.listed { return false }
            // Past Reminders is its own list, over every task.
            if !pastReminders, !view.holds(item, today: today) { return false }
            if !query.isEmpty, !item.task.text.localizedStandardContains(query),
                !item.title.localizedStandardContains(query)
            {
                return false
            }
            if !pastReminders { return true }
            guard !item.task.done, let reminder = item.task.reminder,
                let at = reminder.day.date(minutes: reminder.minutes, calendar)
            else { return false }
            return at < now
        }
        let grouped = Dictionary(grouping: shown) { TaskGroup(placed($0).task, now: now, calendar: calendar) }
        return allCases.compactMap { group in
            guard let items = grouped[group] else { return nil }
            return (
                group,
                items.map { (real: $0, at: placed($0)) }.sorted { order.precedes($0.at, $1.at) }.map(\.real)
            )
        }
    }
}

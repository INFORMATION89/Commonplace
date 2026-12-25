import Foundation

/// How a task line reads in a note's preview (the note list, search, pinned, stickies): its words, then one short date and a
/// bell and/or repeat mark, never the written markers or `#task`. Display only: no file changes.
struct TaskPreview: Equatable {
    /// The task's words, without markers or the tag.
    var text: String
    /// One date, short ("Jan 4"): the due date, or else the reminder's day. Nil when none was readable.
    var date: String?
    /// The date is the reminder's, not the due date.
    var dateIsReminder = false
    var reminder = false
    var repeats = false

    /// What VoiceOver says after the words.
    var spoken: String {
        [
            date.map { (dateIsReminder ? "reminder " : "due ") + $0 },
            reminder && !dateIsReminder ? "has a reminder" : nil,
            repeats ? "repeats" : nil,
        ].compactMap { $0 }.joined(separator: ", ")
    }

    private static let markers: [Unicode.Scalar] = ["📅", "⏰", "🔁", "✅"]

    /// The preview as a task shows it, or nil when it carries no marker and no `#task`, so it stays as written. A preview cut
    /// in the middle of a marker keeps what came before it and shows only what was whole.
    static func read(_ preview: String, now: Date, calendar: Calendar) -> TaskPreview? {
        let tagged = preview.contains(TaskTag.written) && TaskTag.marks(preview)
        guard tagged || markers.contains(where: { preview.marked($0) }) else { return nil }
        let day = Day.calendar(calendar.timeZone)
        // A whole task line is read by the task parser. The core's preview may have dropped the list mark or the box.
        let line =
            preview.firstMatch(of: /^\s*(?:[-*+]|\d+[.)])\s+\[[ xX]\]\s/) != nil
            ? preview : "- [ ] " + preview
        var result: TaskPreview
        if let task = TaskLine(line, number: 0), task.head != nil {
            result = TaskPreview(text: task.title)
            result.reminder = task.reminder != nil
            result.repeats = task.repeats != nil
            if let due = task.due {
                result.date = short(due, now: now, calendar: day, locale: calendar.locale)
            } else if let moment = task.reminder {
                result.date = short(moment.day, now: now, calendar: day, locale: calendar.locale)
                result.dateIsReminder = true
            }
        } else {
            result = cut(preview, now: now, calendar: day, locale: calendar.locale)
        }
        result.text = result.text.replacing(/\s*#task(?![\w-])/, with: "").trimmingCharacters(
            in: .whitespaces)
        // Only a bare tag or marker would leave nothing to show: keep the preview as it was.
        return result.text.isEmpty ? nil : result
    }

    /// A line that was cut, or whose markers cannot be told apart: the words before the first marker, and every part that is whole.
    private static func cut(_ line: String, now: Date, calendar: Calendar, locale: Locale?) -> TaskPreview {
        let first = line.firstIndex { $0.unicodeScalars.contains { markers.contains($0) } } ?? line.endIndex
        var words = String(line[..<first])
        words = String(words.replacing(/^\s*(?:(?:[-*+]|\d+[.)])\s+)?\[[ xX]\]\s*/, with: ""))
        var result = TaskPreview(text: words.trimmingCharacters(in: .whitespaces))
        let rest = line[first...]
        result.reminder = rest.marked("⏰")
        result.repeats = rest.marked("🔁")
        // The date after the due mark, else after the reminder mark, if it is whole.
        func day(after mark: Unicode.Scalar) -> Day? {
            guard let at = rest.firstIndex(where: { $0.unicodeScalars.contains(mark) }) else { return nil }
            return rest[at...].firstMatch(of: /\d{4}-\d{2}-\d{2}/).flatMap { Day(String($0.output)) }
        }
        if let due = day(after: "📅") {
            result.date = short(due, now: now, calendar: calendar, locale: locale)
        } else if let moment = day(after: "⏰") {
            result.date = short(moment, now: now, calendar: calendar, locale: locale)
            result.dateIsReminder = true
        }
        return result
    }

    /// "Jan 4", with the year when it is not this one.
    static func short(_ day: Day, now: Date, calendar: Calendar, locale: Locale?) -> String {
        guard let date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
        else { return "" }
        var style = Date.FormatStyle(
            locale: locale ?? .current, calendar: calendar, timeZone: calendar.timeZone
        ).month(.abbreviated).day()
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
        return date.formatted(style)
    }
}

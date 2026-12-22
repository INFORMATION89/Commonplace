import CryptoKit
import Foundation

/// What a task line may say about time (CORE_API contract E), and the reminders that follow from it. Pure: nothing
/// here writes a note or asks the system for anything.
struct Schedule: Equatable {
    var due: Day?
    var dueMinutes: Int?
    var reminder: Moment?
    var repeats: String?
}

extension Day {
    var written: String { String(format: "%04d-%02d-%02d", year, month, day) }
    private static let neutral = Day.calendar(TimeZone(identifier: "UTC") ?? .current)
    func adding(days: Int) -> Day {
        let calendar = Day.neutral
        guard let date = date(minutes: 12 * 60, calendar), let next = calendar.date(byAdding: .day, value: days, to: date)
        else { return self }
        return Day(next, calendar)
    }
    func days(to other: Day) -> Int {
        let calendar = Day.neutral
        guard let from = date(minutes: 12 * 60, calendar), let to = other.date(minutes: 12 * 60, calendar) else { return 0 }
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }
}

extension Repeat {
    /// A monthly or yearly rule respelled for a new due day, keeping its end; any other rule as it is.
    static func respelled(_ rule: String, for due: Day) -> String {
        guard let parts = split(rule) else { return rule }
        let spelled: String
        switch Repeat(parts.rule) {
        case .monthly: spelled = monthlyRule(for: due)
        case .yearly: spelled = yearlyRule(for: due)
        // The 28th of an ordinary February is where this rule rests between leap years.
        case .leapDay:
            let rests = due.month == 2 && due.day == Day.length(of: 2, in: due.year)
            spelled = rests ? parts.rule : "every year"
        default: return rule
        }
        return joined(spelled, until: parts.until)
    }

    /// How a yearly repeat from this day is spelled, so that 29 February is remembered.
    static func yearlyRule(for due: Day) -> String {
        due.month == 2 && due.day == 29 ? leapDayRule : "every year"
    }

    /// How a monthly repeat from this day is spelled, so that short months do not move it for good.
    static func monthlyRule(for due: Day) -> String {
        switch due.day {
        case 31: "every month on the last"
        case 29, 30: "every month on the \(due.day)th"
        default: "every month"
        }
    }
}

extension TaskLine {
    private static func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    var schedule: Schedule { Schedule(due: due, dueMinutes: dueMinutes, reminder: reminder, repeats: repeats) }

    /// Whether the dates of this line can be written without touching anything else.
    var canSchedule: Bool {
        guard let head, !text.isEmpty, !line.marked("✅") else { return false }
        // A repeat the app cannot follow was written for something else to read: the line is left as it is.
        if let repeats, Repeat(repeats) == nil { return false }
        return head.firstMatch(of: /\s\^[\w-]+$/) == nil
    }

    /// The line saying this instead, or nil when it cannot or already does. Only the markers at the end differ.
    func line(with next: Schedule) -> String? {
        guard canSchedule, let head, next != schedule, next.repeats == nil || next.due != nil,
              next.repeats.map({ Repeat($0) != nil }) ?? true else { return nil }
        var fields: [String] = []
        if next.due != nil, let minutes = next.dueMinutes { fields.append("(due \(TaskLine.clock(minutes)))") }
        if let reminder = next.reminder { fields.append("⏰ \(reminder.day.written) \(TaskLine.clock(reminder.minutes))") }
        if let due = next.due { fields.append("📅 \(due.written)") }
        if let repeats = next.repeats { fields.append("🔁 \(repeats)") }
        let trail = String(line.reversed().prefix(while: \.isWhitespace).reversed())
        let written = head + fields.map { " " + $0 }.joined() + trail
        // Read back before it is offered: "(due 17:00)" typed as text would otherwise become the time of a new date.
        guard let read = TaskLine(written, number: number), read.schedule == next, read.text == text else { return nil }
        return written
    }

    /// What completing an open task makes of its line, wherever it was asked from: a repeat moves on, any other box
    /// is checked. Nil when it cannot be done.
    func completion(now: Date, calendar: Calendar) -> String? {
        line.marked("🔁") ? advanced(now: now, calendar: calendar) : checked(true)
    }

    /// The line moved to its next occurrence, box still open: counted from the scheduled date, and past any that
    /// have already gone by. When that falls after the rule's last day, the box is checked and every date stays.
    /// Nil when the rule cannot be followed.
    func advanced(now: Date, calendar: Calendar) -> String? {
        guard canSchedule, !done, let due, let repeats, let parts = Repeat.split(repeats),
              var rule = Repeat(parts.rule) else { return nil }
        var spelled = parts.rule
        if rule == .yearly { spelled = Repeat.yearlyRule(for: due) }
        if rule == .monthly(on: nil), due.day >= 29 { spelled = Repeat.monthlyRule(for: due) }
        guard let anchored = Repeat(spelled) else { return nil }
        rule = anchored
        let today = Day(now, calendar)
        var next = rule.next(after: due)
        // A daily or weekly rule left for years starts at its last date up to today, not one step at a time.
        if rule == .daily || rule == .weekly {
            let step = rule == .daily ? 1 : 7
            let skip = due.days(to: today) / step * step
            if skip > step { next = due.adding(days: skip) }
        }
        while next < today || (next == today && !(dueMinutes.flatMap { next.date(minutes: $0, calendar) }.map { $0 > now } ?? false)) {
            let later = rule.next(after: next)
            guard later > next else { return nil }
            next = later
        }
        if let until = parts.until, next > until { return checked(true) }
        var moved = schedule
        (moved.due, moved.repeats) = (next, Repeat.joined(spelled, until: parts.until))
        moved.reminder = reminder.map { Moment(day: $0.day.adding(days: due.days(to: next)), minutes: $0.minutes) }
        return line(with: moved)
    }
}

enum Snooze: String, CaseIterable {
    case tenMinutes, hour, evening, morning

    var name: String {
        switch self {
        case .tenMinutes: "In 10 Minutes"
        case .hour: "In 1 Hour"
        case .evening: "This Evening"
        case .morning: "Tomorrow Morning"
        }
    }

    /// Nil once the time has gone by.
    func date(after now: Date, calendar: Calendar) -> Date? {
        let today = Day(now, calendar)
        switch self {
        case .tenMinutes: return now.addingTimeInterval(10 * 60)
        case .hour: return now.addingTimeInterval(60 * 60)
        case .evening:
            return today.date(minutes: AppConfig.snoozeHours.evening * 60, calendar).flatMap { $0 > now ? $0 : nil }
        case .morning: return today.adding(days: 1).date(minutes: AppConfig.snoozeHours.morning * 60, calendar)
        }
    }
}

/// One alert this Mac should have waiting.
struct TaskAlert: Equatable, Identifiable {
    var id: String
    var item: NoteTask
    var fire: Date
    /// Another line of the note reads the same, so nothing done from this alert may touch either.
    var ambiguous = false

    /// A task is its note and its exact line, so an edited line is a new alert and the old one goes.
    static func id(note: String, line: String) -> String {
        let digest = SHA256.hash(data: Data(line.utf8)).map { String(format: "%02x", $0) }.joined()
        return "task:\(note):\(digest)"
    }

    /// The id of the line an alert is for: identical lines after the first add a number to it.
    static func lineID(_ alert: String) -> String {
        alert.split(separator: ":").prefix(3).joined(separator: ":")
    }

    /// How many lines of its note read like this task's.
    static func lines(like item: NoteTask, in tasks: [NoteTask]) -> Int {
        tasks.filter { $0.noteID == item.noteID && $0.task.line == item.task.line }.count
    }

    /// Reminders still to come, soonest first. A conflict copy holds the same lines and alerts for none of them.
    /// What Settings says about how much is really waiting. macOS holds only so many, and only the running app adds more.
    static func coverage(scheduled: Int, total: Int, unread: Bool) -> String {
        var text = scheduled < total
            ? "Scheduled on this Mac: \(scheduled) of \(total) upcoming reminders. The later ones are scheduled only while Commonplace is open, so open it now and then."
            : "Scheduled on this Mac: \(scheduled)."
        if unread { text += " Some notes could not be read, so their reminders may be missing." }
        return text + " Other devices keep their own settings."
    }

    static func plan(
        _ tasks: [NoteTask], allowed: Bool, overrides: [String: Bool] = [:], snoozed: [String: Date] = [:], now: Date,
        calendar: Calendar, limit: Int = AppConfig.pendingAlerts
    ) -> [TaskAlert] {
        var found: [String: TaskAlert] = [:]
        // Identical lines cannot be told apart. Each keeps its own alert; a choice stored for the line holds for all.
        var alike: [String: Int] = [:]
        for item in tasks { alike[id(note: item.noteID, line: item.task.line), default: 0] += 1 }
        var seen: [String: Int] = [:]
        for item in tasks where !item.task.done && !item.path.contains(" (conflict ") {
            guard let reminder = item.task.reminder else { continue }
            let line = TaskAlert.id(note: item.noteID, line: item.task.line)
            guard overrides[line] ?? allowed else { continue }
            seen[line, default: 0] += 1
            let count = seen[line, default: 1]
            let id = count == 1 ? line : "\(line):\(count)"
            let snooze = snoozed[id].flatMap { $0 > now ? $0 : nil }
            guard let fire = snooze ?? reminder.day.date(minutes: reminder.minutes, calendar), fire > now else { continue }
            found[id] = TaskAlert(id: id, item: item, fire: fire, ambiguous: alike[line, default: 0] > 1)
        }
        return Array(found.values.sorted { ($0.fire, $0.id) < ($1.fire, $1.id) }.prefix(limit))
    }

    /// What the system is given to find the task again. No note text goes into its store.
    static func userInfo(note: String) -> [String: String] { ["note": note] }

    /// The one task in the note that reads as it did when the alert was made, done or not. Nil when none does or more
    /// than one does.
    static func match(_ tasks: [NoteTask], note: String, id: String) -> NoteTask? {
        let same = tasks.filter { $0.noteID == note && TaskAlert.id(note: note, line: $0.task.line) == id }
        return same.count == 1 ? same[0] : nil
    }

    /// The device's choice follows a line the app itself rewrote. It stays on the earlier line too, so that an
    /// Undo, here or in the editor, finds it again.
    static func moved(_ overrides: [String: Bool], from old: String, to new: String) -> [String: Bool] {
        var next = overrides
        if let choice = next[old] { next[new] = choice }
        return next
    }

    /// Choices whose task is gone, keeping those an Undo could bring back. Only for a complete read of the library.
    static func pruned(_ overrides: [String: Bool], tasks: [NoteTask], keeping: Set<String> = []) -> [String: Bool] {
        let present = Set(tasks.map { id(note: $0.noteID, line: $0.task.line) }).union(keeping)
        return overrides.filter { present.contains($0.key) }
    }
}

/// What a rebuild may cancel or forget, decided per note: an alert's own note was read, or every note was. A note
/// that could not be read is not a task that is gone.
struct AlertCleanup {
    var read: Set<String>
    var complete: Bool

    func settled(_ note: String?) -> Bool { complete || note.map(read.contains) == true }

    /// The note an alert or line id names.
    static func note(of id: String) -> String? {
        let parts = id.split(separator: ":")
        return parts.count > 2 ? String(parts[1]) : nil
    }

    /// Waiting alerts, by id and note, that stay only because their note was not read. They still take a place.
    func kept(_ waiting: [String: String?]) -> Int { waiting.values.filter { !settled($0) }.count }

    func cancelled(_ waiting: [String: String?], planned: Set<String>) -> [String] {
        waiting.filter { !planned.contains($0.key) && settled($0.value) }.map(\.key)
    }

    /// Shown alerts whose line is no longer an open task.
    func removed(_ shown: [String: String?], open: Set<String>) -> [String] {
        shown.filter { !open.contains(TaskAlert.lineID($0.key)) && settled($0.value) }.map(\.key)
    }

    func snoozed(_ snoozed: [String: Date], open: Set<String>, keeping: Set<String>, now: Date) -> [String: Date] {
        snoozed.filter {
            !settled(Self.note(of: $0.key)) || (open.contains($0.key) || keeping.contains($0.key)) && $0.value > now
        }
    }

    func overrides(_ overrides: [String: Bool], tasks: [NoteTask], keeping: Set<String>) -> [String: Bool] {
        let pruned = TaskAlert.pruned(overrides, tasks: tasks, keeping: keeping)
        return overrides.filter { pruned[$0.key] != nil || !settled(Self.note(of: $0.key)) }
    }
}

/// "Alert on this device" for one reminder.
enum Alerting: Hashable {
    case device, on, off

    init(_ stored: Bool?) { self = stored.map { $0 ? .on : .off } ?? .device }
    /// Nil removes the choice.
    var stored: Bool? { self == .device ? nil : self == .on }
}

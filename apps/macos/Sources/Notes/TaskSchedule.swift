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
        guard let date = date(minutes: 12 * 60, calendar),
            let next = calendar.date(byAdding: .day, value: days, to: date)
        else { return self }
        return Day(next, calendar)
    }
    func days(to other: Day) -> Int {
        let calendar = Day.neutral
        guard let from = date(minutes: 12 * 60, calendar), let to = other.date(minutes: 12 * 60, calendar)
        else { return 0 }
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
        case .weeklyOn: spelled = named("every week", on: due)
        case .annual: spelled = named("every year", on: due)
        default: return rule
        }
        return joined(spelled, until: parts.until)
    }

    /// A rule with no end, naming `day` when it does not already name a day: what keeps the schedule when one
    /// occurrence is moved. A daily rule, and one that names its day, stay as they are.
    static func named(_ rule: String, on day: Day) -> String {
        switch Repeat(rule) {
        case .weekly: "every week on \(weekdays[weekday(of: day) - 1])"
        case .monthly(on: nil):
            day.day == 31 ? "every month on the last" : "every month on the \(ordinal(day.day))"
        case .yearly:
            day.month == 2 && day.day == 29
                ? leapDayRule : "every \(months[day.month - 1]) on the \(ordinal(day.day))"
        default: rule
        }
    }

    private static func ordinal(_ day: Int) -> String {
        switch day {
        case 1, 21, 31: "\(day)st"
        case 2, 22: "\(day)nd"
        case 3, 23: "\(day)rd"
        default: "\(day)th"
        }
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
    private static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    var schedule: Schedule {
        Schedule(due: due, dueMinutes: dueMinutes, reminder: reminder, repeats: repeats)
    }

    /// Whether the dates of this line can be written without touching anything else.
    var canSchedule: Bool {
        guard let head, !text.isEmpty, !line.marked("✅") else { return false }
        // A repeat the app cannot follow was written for something else to read: the line is left as it is.
        if let repeats, !Repeat.follows(repeats, due: due) { return false }
        return head.firstMatch(of: /\s\^[\w-]+$/) == nil
    }

    /// The line saying this instead, or nil when it cannot or already does. Only the markers at the end differ.
    func line(with next: Schedule) -> String? {
        guard canSchedule, let head, next != schedule, next.repeats == nil || next.due != nil,
            next.repeats.map({ Repeat.follows($0, due: next.due) }) ?? true
        else { return nil }
        var fields: [String] = []
        if next.due != nil, let minutes = next.dueMinutes {
            fields.append("(due \(TaskLine.clock(minutes)))")
        }
        if let reminder = next.reminder {
            fields.append("⏰ \(reminder.day.written) \(TaskLine.clock(reminder.minutes))")
        }
        if let due = next.due { fields.append("📅 \(due.written)") }
        if let repeats = next.repeats { fields.append("🔁 \(repeats)") }
        let trail = String(line.reversed().prefix(while: \.isWhitespace).reversed())
        // Taking away a task's last date keeps it in Tasks (D-119): only then is the tag added.
        let keeps = fields.isEmpty && !TaskTag.marks(text)
        let words = keeps ? text + " " + TaskTag.written : text
        let written = head + (keeps ? " " + TaskTag.written : "") + fields.map { " " + $0 }.joined() + trail
        // Read back before it is offered: "(due 17:00)" typed as text would otherwise become the time of a new date.
        guard let read = TaskLine(written, number: number), read.schedule == next, read.text == words,
            !fields.isEmpty || read.listed
        else { return nil }
        return written
    }

    /// What completing an open task makes of its line, wherever it was asked from: a repeat moves on, any other box
    /// is checked. Nil when it cannot be done.
    func completion(now: Date, calendar: Calendar) -> String? {
        line.marked("🔁") ? advanced(now: now, calendar: calendar) : checked(true)
    }

    /// The line moved to its next occurrence, box still open: counted from the scheduled date, or from the day an
    /// occurrence moved earlier was first due, and past any that have already gone by. When that falls after the rule's last day, the box is checked and every date stays.
    /// Nil when the rule cannot be followed.
    func advanced(now: Date, calendar: Calendar) -> String? {
        guard canSchedule, !done, let due, let repeats, let parts = Repeat.split(repeats),
            var rule = Repeat(parts.rule)
        else { return nil }
        var spelled = parts.rule
        let anchor = parts.movedFrom ?? due
        if rule == .yearly { spelled = Repeat.yearlyRule(for: anchor) }
        if rule == .monthly(on: nil), anchor.day >= 29 { spelled = Repeat.monthlyRule(for: anchor) }
        guard let anchored = Repeat(spelled) else { return nil }
        rule = anchored
        let today = Day(now, calendar)
        var next = rule.next(after: anchor)
        // A daily or weekly rule left for years starts at its last date up to today, not one step at a time.
        let step: Int? =
            switch rule {
            case .daily: 1
            case .weekly, .weeklyOn: 7
            default: nil
            }
        if let step, next < today { next = next.adding(days: next.days(to: today) / step * step) }
        while next < today
            || (next == today
                && !(dueMinutes.flatMap { next.date(minutes: $0, calendar) }.map { $0 > now } ?? false))
        {
            let later = rule.next(after: next)
            guard later > next else { return nil }
            next = later
        }
        // The last completion only ticks the box, even with an original day: the editor takes no other change with it.
        if let until = parts.until, next > until { return checked(true) }
        var moved = schedule
        (moved.due, moved.repeats) = (next, Repeat.joined(spelled, until: parts.until))
        moved.reminder = reminder.map {
            Moment(day: $0.day.adding(days: due.days(to: next)), minutes: $0.minutes)
        }
        return line(with: moved)
    }
}

/// What saving a schedule over a task's line comes to: a schedule to write, or a question to ask first.
enum DateChange {
    case write(Schedule)
    case ask(RepeatMove)

    /// A repeating task's reminder moves as far as its date, unless this edit set the reminder. The person is asked
    /// only when the two answers differ; a move that keeps the rule's days keeps the rule as written.
    init(_ task: TaskLine, to edited: Schedule, now: Date, calendar: Calendar) {
        let old = task.schedule
        guard task.canSchedule, let from = old.due, let to = edited.due, from != to, old.repeats != nil else {
            self = .write(edited)
            return
        }
        var next = edited
        var movesReminder = false
        if let reminder = old.reminder, edited.reminder == reminder {
            next.reminder = Moment(
                day: reminder.day.adding(days: from.days(to: to)), minutes: reminder.minutes)
            movesReminder = true
        }
        let followed = Repeat.respelled(old.rule, for: to)
        // No repeat any more, or one the person chose in this edit; a daily rule means the same either way.
        guard next.repeats != nil, next.rule == old.rule || next.rule == followed, Repeat(old.rule) != .daily
        else {
            self = .write(next)
            return
        }
        // The first original day is kept however often the occurrence is moved.
        let original = old.movedFrom ?? from
        let kept = Repeat.named(old.rule, on: original)
        let sameDays = Repeat.named(followed, on: to) == kept
        var all = next
        all.repeats = Repeat.joined(sameDays ? old.rule : followed, until: next.until)
        guard !sameDays || to < original else {
            self = .write(all)
            return
        }
        var only = next
        only.repeats = Repeat.joined(kept, until: next.until, movedFrom: to < original ? original : nil)
        func following(_ schedule: Schedule) -> Day? {
            guard let line = task.line(with: schedule),
                let done = TaskLine(line, number: task.number)?.completion(now: now, calendar: calendar),
                let read = TaskLine(done, number: task.number), !read.done
            else { return nil }
            return read.due
        }
        let onlyNext = following(only)
        let allNext = following(all)
        // A postponed date put back on the rule's days: nothing lies between, so no original day is needed. With both
        // completions final the two can still differ once the end day is moved later, so that is asked about.
        guard !sameDays || onlyNext != allNext || onlyNext == nil else {
            self = .write(all)
            return
        }
        self = .ask(
            RepeatMove(
                only: only, all: all, onlyNext: onlyNext, allNext: allNext, movesReminder: movesReminder))
    }
}

/// The question asked when the due date of a repeating task is moved: this occurrence alone, or the schedule too.
struct RepeatMove: Equatable {
    /// The date moved, the schedule kept.
    var only: Schedule
    /// The rule following the new date.
    var all: Schedule
    /// The day completing would move the task to after each choice, or nil when that completion would be final.
    var onlyNext: Day?
    var allNext: Day?
    /// Whether the task has a reminder that moves with its date.
    var movesReminder: Bool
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
            return today.date(minutes: AppConfig.snoozeHours.evening * 60, calendar).flatMap {
                $0 > now ? $0 : nil
            }
        case .morning:
            return today.adding(days: 1).date(minutes: AppConfig.snoozeHours.morning * 60, calendar)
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
        var text =
            scheduled < total
            ? "Scheduled on this Mac: \(scheduled) of \(total) upcoming reminders. The later ones are scheduled only while Commonplace is open, so open it now and then."
            : "Scheduled on this Mac: \(scheduled)."
        if unread { text += " Some notes could not be read, so their reminders may be missing." }
        return text + " Other devices keep their own settings."
    }

    static func plan(
        _ tasks: [NoteTask], allowed: Bool, overrides: [String: Bool] = [:], snoozed: [String: Date] = [:],
        now: Date,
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
            guard let fire = snooze ?? reminder.day.date(minutes: reminder.minutes, calendar), fire > now
            else { continue }
            found[id] = TaskAlert(id: id, item: item, fire: fire, ambiguous: alike[line, default: 0] > 1)
        }
        return Array(found.values.sorted { ($0.fire, $0.id) < ($1.fire, $1.id) }.prefix(limit))
    }

    /// What the system is given to find the task and its note's file again. No note text goes into its store.
    static func userInfo(note: String, path: String, written: String? = nil) -> [String: String] {
        var info = ["note": note, "path": digest(path: path)]
        info["written"] = written
        return info
    }

    /// Stands for a note's path, however its name is spelled in Unicode.
    static func digest(path: String) -> String {
        SHA256.hash(data: Data(path.precomposedStringWithCanonicalMapping.utf8)).map {
            String(format: "%02x", $0)
        }
        .joined()
    }

    /// Tells an unchanged request from one to replace: what it shows and does, and where its note is.
    static func stamp(note: String, path: String, shown: [String]) -> String {
        id(note: note, line: (shown + [digest(path: path)]).joined(separator: "\n"))
    }

    /// What an alert says when task content is not to be shown.
    static let hidden = (title: "Task reminder", body: "Open Commonplace to see it.")

    /// The one task in the note that reads as it did when the alert was made, done or not. Nil when none does or more
    /// than one does.
    static func match(_ tasks: [NoteTask], note: String, id: String) -> NoteTask? {
        let same = tasks.filter { $0.noteID == note && TaskAlert.id(note: note, line: $0.task.line) == id }
        return same.count == 1 ? same[0] : nil
    }

    /// Snoozes and device choices are stored as "alert id@file@written id": the file's path digest and the `id:`
    /// written in it, empty when it has none. So two files never share an entry.
    static func key(_ alert: String, path: String, written: String?) -> String {
        "\(alert)@\(digest(path: path))@\(written ?? "")"
    }

    /// A stored key in parts. `file` is nil for entries of an earlier build, which were the alert id alone.
    static func parts(_ key: String) -> (alert: String, file: (path: String, written: String?)?) {
        let parts = key.split(separator: "@", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { return (key, nil) }
        return (parts[0], (parts[1], parts[2].isEmpty ? nil : parts[2]))
    }

    /// The device's choice follows a line the app itself rewrote. It stays on the earlier line too, so that an
    /// Undo, here or in the editor, finds it again.
    static func moved(_ overrides: [String: Bool], from old: String, to new: String) -> [String: Bool] {
        var next = overrides
        for (key, choice) in overrides where parts(key).alert == old {
            next[new + key.dropFirst(old.count)] = choice
        }
        return next
    }

    /// The device's choice for one line, set or, with nil, taken away. An entry made in another file is left.
    static func choosing(
        _ choice: Bool?, in overrides: [String: Bool], id: String, path: String, written: String?
    ) -> [String: Bool] {
        let file = digest(path: path)
        var next = overrides.filter {
            let (alert, other) = parts($0.key)
            return alert != id || (other.map { $0.path != file } ?? false)
        }
        next[key(id, path: path, written: written)] = choice
        return next
    }

    /// Puts an earlier choice back on a line whose note may have been renamed since: nothing made under the old
    /// path may outlive it, or the reminders would bring that back under the new one.
    static func restoring(
        _ choice: Bool?, in overrides: [String: Bool], id: String, from old: String, to path: String,
        written: String?
    ) -> [String: Bool] {
        let cleared = choosing(nil, in: overrides, id: id, path: old, written: nil)
        return choosing(choice, in: cleared, id: id, path: path, written: written)
    }

    /// Choices whose task is gone, keeping those an Undo could bring back. Only for a complete read of the library.
    static func pruned(_ overrides: [String: Bool], tasks: [NoteTask], keeping: Set<String> = []) -> [String:
        Bool]
    {
        let present = Set(tasks.map { id(note: $0.noteID, line: $0.task.line) }).union(keeping)
        return overrides.filter { present.contains(parts($0.key).alert) }
    }
}

/// The `id:` a note's own front matter declares, lowercased. The core says only whether it is the id the note has
/// now (`hasStableId`); a copy's is not, and alerts must know what it says.
enum WrittenID {
    static func declared(in text: String) -> String? {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard lines.first == "---",
            let end = lines.dropFirst().firstIndex(where: { $0 == "---" || $0 == "..." })
        else { return nil }
        for line in lines[1..<end] {
            for key in ["id:", "\"id\":", "'id':"] where line.hasPrefix(key) {
                var value = line.dropFirst(key.count)
                guard value.first.map({ $0 == " " || $0 == "\t" }) ?? false else { continue }
                if let comment = value.range(of: " #") { value = value[..<comment.lowerBound] }
                let id = value.trimmingCharacters(
                    in: CharacterSet.whitespaces.union(.init(charactersIn: "\"'")))
                return id.isEmpty ? nil : id.lowercased()
            }
        }
        return nil
    }
}

/// What a rebuild does with the alerts already there. A note that was not read is not a task that is gone, so its
/// alerts stay; they are known by their note's path, since a note without an id line changes id at every launch.
struct AlertCleanup {
    /// Path digests of the note files that were not read. Nil when the files could not be listed.
    var unread: Set<String>?

    /// The id each note file that was read has now, by its path digest.
    var read: [String: String]

    /// The `id:` written in each read file that has one, by path digest. A copy's differs from the id it has now.
    var written: [String: String]

    init(unread paths: Set<String>?, read notes: [String: String] = [:], written ids: [String: String] = [:])
    {
        func digests(_ values: [String: String]) -> [String: String] {
            Dictionary(
                values.map { (TaskAlert.digest(path: $0.key), $0.value) },
                uniquingKeysWith: { first, _ in first })
        }
        unread = paths.map { Set($0.map(TaskAlert.digest(path:))) }
        (read, written) = (digests(notes), digests(ids))
    }

    /// Every note was listed and read.
    var complete: Bool { unread?.isEmpty == true }

    /// What a click or button on an alert may work on.
    enum Answer: Equatable {
        /// The alert's own file still declares its note: the task may be completed. Nil when it no longer has it.
        case act(NoteTask?)
        /// Its file cannot be proved: nothing in a note is changed. The task, when it can be told which it is.
        case open(NoteTask?)
        /// The alert's note was not read, so nothing is changed and no other note is opened for it.
        case unreadable
    }

    static let unreadableNotice = Notice(
        kind: .error, title: "That note can't be read right now", message: "Nothing was changed.")

    /// What to say after Complete was asked for and the note was only opened; nil leaves the screen as it is.
    /// `found` is the alert's task, `located` whether its note was found, `opened` whether that note is now open,
    /// `before` and `after` the message on screen around the opening. A message the opening raised, a warning or an
    /// error is never replaced: it is added to.
    static func completeNotice(
        found: TaskLine?, written: Bool, located: Bool = true, opened: Bool, before: Notice?, after: Notice?
    ) -> Notice? {
        guard !written, found?.done != true else { return nil }
        let title = "The task was not completed"
        if let after, after != before || after.kind != .info {
            // "Its line changed" already says the task was left alone.
            let sentence = title + "."
            guard after != NotesModel.taskNotFoundNotice, !after.message.contains(sentence) else {
                return nil
            }
            let message = [after.message, sentence].filter { !$0.isEmpty }.joined(separator: " ")
            return Notice(
                kind: after.kind, title: after.title, message: message, undo: after.undo, reveal: after.reveal
            )
        }
        let message: String
        if !opened {
            message = "Its note could not be opened."
        } else if let found {
            let stuck = found.line.marked("🔁") && found.advanced(now: Date(), calendar: Day.calendar()) == nil
            message = stuck ? "Change its dates in the note." : "You can tick it in the note."
        } else {
            message = located ? "Its line changed or was already completed." : "Check it in its note."
        }
        return Notice(kind: .warning, title: title, message: message)
    }

    static func unreadableSnooze(scheduled: Bool) -> Notice {
        Notice(
            kind: .error, title: "That note can't be read right now",
            message: scheduled
                ? "Nothing in it was changed. The reminder will come again."
                : "The reminder was not snoozed.")
    }

    /// `path` is the alert's digest and `written` the id its file declared; alerts from an earlier build have no path.
    func answer(_ tasks: [NoteTask], note: String, id: String, path: String?, written declared: String? = nil)
        -> Answer
    {
        let found = TaskAlert.match(tasks, note: note, id: id)
        guard let path else { return complete ? .open(found) : .unreadable }
        if read[path] == nil, isUnread(path) { return .unreadable }
        guard let file = file(of: note, path: path, declared: declared), let current = read[file] else {
            return .open(nil)
        }
        let prefix = "task:\(note):"
        guard id.hasPrefix(prefix) else { return .open(nil) }
        let inFile = tasks.filter { TaskAlert.digest(path: $0.path) == file }
        let task = TaskAlert.match(inFile, note: current, id: "task:\(current):" + id.dropFirst(prefix.count))
        return file == path && written[file] == note ? .act(task) : .open(task)
    }

    /// The read file an alert's note is in: its own while that is still the same note, otherwise the only one that
    /// declares its id, or has it now when its own file is gone. A new file under an old name is not the same note.
    private func file(of note: String, path: String, declared: String?) -> String? {
        let declaring = written.filter { $0.value == note }.map(\.key)
        if read[path] != nil {
            // A copy, or a note whose id the core replaces, has a new id each launch and the same written one.
            if declared != nil && written[path] == declared { return path }
            if written[path] == note || read[path] == note || (written[path] == nil && declaring.isEmpty) {
                return path
            }
        }
        if declaring.count == 1 { return declaring[0] }
        return read[path] == nil ? only(note) : nil
    }

    /// The one read file that has this id now, once every note was read.
    private func only(_ note: String) -> String? {
        let found = read.filter { $0.value == note }.map(\.key)
        return complete && found.count == 1 ? found[0] : nil
    }

    /// Whether the alert's note was found, so that a line missing from it really is missing.
    func locates(_ note: String, path: String?, written declared: String?) -> Bool {
        guard let path else { return read.values.contains(note) }
        return file(of: note, path: path, declared: declared) != nil
    }

    /// The note to open for an alert: the one now in its file, or else the one it was made for.
    func note(_ id: String, path: String?, written declared: String? = nil) -> String {
        path.flatMap { file(of: id, path: $0, declared: declared) }.flatMap { read[$0] } ?? id
    }

    /// Complete is offered only where it can work: the file declares the id the alert is made under.
    static func offersComplete(_ item: NoteTask, written: String?) -> Bool {
        written == item.noteID && item.canCheck()
    }

    /// Whether the read file at an entry's path is still the one it was made in. A file without a written id is
    /// only the same while it has none, or while it keeps the id the entry names.
    private func isSame(_ note: String, _ file: (path: String, written: String?)) -> Bool {
        guard let current = read[file.path] else { return false }
        return written[file.path] == file.written || (file.written == nil && current == note)
    }

    /// Stored snoozes and choices under the id their file has now. A renamed file is followed only once every note was
    /// read, and only when exactly one file declares its written id or, its old path being gone, has its id now.
    /// `homes` is where an earlier build kept each line's file. Of two that meet, the current one stays.
    func following<Value>(_ stored: [String: Value], tasks: [NoteTask], homes: [String: String] = [:])
        -> [String: Value]
    {
        var kept: [String: Value] = [:]
        var moved: [String: Value] = [:]
        for (key, value) in stored {
            var (alert, file) = TaskAlert.parts(key)
            if file == nil {
                let line = TaskAlert.lineID(alert)
                let paths = Set(
                    tasks.filter { TaskAlert.id(note: $0.noteID, line: $0.task.line) == line }
                        .map { TaskAlert.digest(path: $0.path) })
                // Guessed from the lines only when no copy can be hiding among unread notes.
                if let path = homes[line] ?? (complete && paths.count == 1 ? paths.first : nil) {
                    file = (path, written[path])
                }
            }
            var parts = alert.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard var file, parts.count > 2 else {
                kept[key] = value
                continue
            }
            if complete, !isSame(parts[1], file) {
                let declaring = file.written.map { id in written.filter { $0.value == id }.map(\.key) } ?? []
                if declaring.count == 1 {
                    file.path = declaring[0]
                } else if read[file.path] == nil, let path = only(parts[1]) {
                    file = (path, written[path])
                }
            }
            if isSame(parts[1], file), let current = read[file.path] {
                parts[1] = current
                file.written = written[file.path]
            }
            alert = parts.joined(separator: ":")
            let next = "\(alert)@\(file.path)@\(file.written ?? "")"
            if next == key { kept[next] = value } else { moved[next] = value }
        }
        return kept.merging(moved) { current, _ in current }
    }

    /// Those that may be applied now, by alert id: each only to the file it was made in, and only once that was read.
    func applicable<Value>(_ stored: [String: Value], tasks: [NoteTask]) -> [String: Value] {
        var lines: [String: String] = [:]
        for item in tasks {
            lines[TaskAlert.id(note: item.noteID, line: item.task.line)] = TaskAlert.digest(path: item.path)
        }
        var found: [String: Value] = [:]
        for (key, value) in stored {
            let (alert, file) = TaskAlert.parts(key)
            guard let file else {
                if found[alert] == nil { found[alert] = value }
                continue
            }
            let note = alert.split(separator: ":").dropFirst().first.map(String.init) ?? ""
            if lines[TaskAlert.lineID(alert)] == file.path, isSame(note, file) { found[alert] = value }
        }
        return found
    }

    /// The snoozes and device choices to keep. None is forgotten until every note was read.
    func remembered(
        snoozed: [String: Date], overrides: [String: Bool], tasks: [NoteTask], open: Set<String>,
        rewritten: Set<String>, now: Date
    ) -> (snoozed: [String: Date], overrides: [String: Bool]) {
        guard complete else { return (snoozed, overrides) }
        return (
            snoozed.filter {
                let alert = TaskAlert.parts($0.key).alert
                return (open.contains(alert) || rewritten.contains(alert)) && $0.value > now
            },
            TaskAlert.pruned(overrides, tasks: tasks, keeping: rewritten)
        )
    }

    private func isUnread(_ path: String?) -> Bool {
        guard let unread else { return true }
        return path.map(unread.contains) == true
    }

    /// A request macOS holds, waiting or shown.
    struct Request: Equatable {
        var path: String?
        /// It already says nothing of the task.
        var hidden = true
    }

    struct Pass {
        /// To add, or to replace under the same id.
        var plan: [TaskAlert]
        var cancel: Set<String>
        /// Left waiting for a note that was not read.
        var kept: Set<String>
        /// Kept ones to reword, same id and time, so that they no longer hold task text.
        var redact: Set<String>
    }

    /// `stored` holds the choices of files that were not read, which `overrides` leaves out.
    func pass(
        _ waiting: [String: Request], upcoming: [TaskAlert], allowed: Bool, overrides: [String: Bool],
        stored: [String: Bool] = [:], showsContent: Bool, limit: Int
    ) -> Pass {
        let paths = Dictionary(
            uniqueKeysWithValues: upcoming.map { ($0.id, TaskAlert.digest(path: $0.item.path)) })
        // Not replaced by the same line in another file: a copy of a note can stand in under its id.
        let held = waiting.filter { isUnread($0.value.path) && paths[$0.key] != $0.value.path }
        var made: [String: Bool] = [:]
        for (key, choice) in stored {
            let (alert, file) = TaskAlert.parts(key)
            if let file { made[alert + "@" + file.path] = choice }
        }
        let kept = Set(held.keys).filter {
            let line = TaskAlert.lineID($0)
            return held[$0]?.path.flatMap { made[line + "@" + $0] } ?? overrides[line] ?? allowed
        }
        let plan = Array(upcoming.filter { !kept.contains($0.id) }.prefix(max(limit - kept.count, 0)))
        let cancel = Set(waiting.keys).subtracting(kept).subtracting(plan.map(\.id))
        let redact: Set<String> = showsContent ? [] : kept.filter { held[$0]?.hidden == false }
        return Pass(plan: plan, cancel: cancel, kept: kept, redact: redact)
    }

    /// Shown alerts whose line is no longer an open task.
    func removed(_ shown: [String: Request], open: Set<String>) -> Set<String> {
        Set(shown.filter { !open.contains(TaskAlert.lineID($0.key)) && !isUnread($0.value.path) }.keys)
    }
}

/// "Alert on this device" for one reminder.
enum Alerting: Hashable {
    case device, on, off

    init(_ stored: Bool?) { self = stored.map { $0 ? .on : .off } ?? .device }
    /// Nil removes the choice.
    var stored: Bool? { self == .device ? nil : self == .on }
}

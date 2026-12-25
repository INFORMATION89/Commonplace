import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

private let calendar = Day.calendar(TimeZone(identifier: "UTC")!)
private func at(_ day: String, _ minutes: Int = 8 * 60) -> Date {
    Day(day)!.date(minutes: minutes, calendar)!
}
private func task(_ line: String) -> TaskLine { TaskLine(line, number: 0)! }
private func item(_ line: String, note: String = "n", path: String = "n.md") -> NoteTask {
    NoteTask(noteID: note, title: "Note", path: path, task: task(line))
}

struct TaskScheduleTests {
    @Test func onlyTheMarkersAtTheEndAreWritten() {
        let line = "  - [ ] Send 📎 the ⏫ details  "
        var schedule = Schedule(due: Day("2026-12-25"), dueMinutes: 17 * 60)
        schedule.reminder = Moment(day: Day("2026-12-24")!, minutes: 9 * 60)
        let written = task(line).line(with: schedule)
        #expect(written == "  - [ ] Send 📎 the ⏫ details (due 17:00) ⏰ 2026-12-24 09:00 📅 2026-12-25  ")
        #expect(task(written!).schedule == schedule)
        // Cleared of its last date, it keeps its place in Tasks by the tag (D-119).
        #expect(task(written!).line(with: Schedule()) == "  - [ ] Send 📎 the ⏫ details #task  ")
        #expect(task(line).line(with: Schedule()) == nil)
    }

    @Test func aLineThatCannotBeRewrittenSafelyIsLeftAlone() {
        let due = Schedule(due: Day("2026-12-25"))
        for line in [
            "- [ ] a 📅 2026-12-25 ⏫", "- [ ] a 📅 2026-12-24 📅 2026-12-26", "- [ ] a ^block",
            "- [x] a ✅ 2026-12-01",
        ] {
            #expect(task(line).line(with: due) == nil)
        }
        #expect(task("- [ ] a").line(with: Schedule(repeats: "every day")) == nil)
    }

    @Test func aMarkerWithAVariationSelectorIsNeverTickedAsAnOrdinaryTask() {
        for marker in ["🔁\u{FE0F} every day", "✅\u{FE0F} 2026-12-01"] {
            let line = "- [ ] a \(marker)"
            #expect(!item(line).canCheck())
        }
        let repeating = "- [ ] a 🔁\u{FE0F} every day"
        #expect(task(repeating).completion(now: at("2026-12-25"), calendar: calendar) == nil)
    }

    @Test func aDailyRepeatLeftForCenturiesAdvancesAtOnce() {
        let line = "- [ ] a 📅 1700-01-01 🔁 every day"
        let began = Date()
        for _ in 0..<200 {
            #expect(
                task(line).advanced(now: at("2026-12-25"), calendar: calendar)
                    == "- [ ] a 📅 2026-12-26 🔁 every day")
        }
        #expect(Date().timeIntervalSince(began) < 2)
    }

    @Test func monthlyFromThe31stComesBackToTheEndOfTheMonth() {
        var line = "- [ ] Rent 📅 2027-01-31 🔁 every month"
        var days: [String] = []
        for now in ["2027-01-31", "2027-02-28", "2027-03-31"] {
            line = task(line).advanced(now: at(now), calendar: calendar)!
            days.append(task(line).due!.written)
        }
        #expect(days == ["2027-02-28", "2027-03-31", "2027-04-30"])
        #expect(line.hasSuffix("🔁 every month on the last"))
        let thirtieth = task("- [ ] a 📅 2027-01-30 🔁 every month").advanced(
            now: at("2027-01-30"), calendar: calendar)!
        #expect(task(thirtieth).advanced(now: at("2027-02-28"), calendar: calendar)!.contains("2027-03-30"))
    }

    @Test func aLateOrEarlyCompletionKeepsTheScheduleAndTheReminderDistance() {
        let line = "- [ ] a ⏰ 2026-12-23 09:00 📅 2026-12-24 🔁 every week"
        #expect(
            task(line).advanced(now: at("2027-01-07"), calendar: calendar)
                == "- [ ] a ⏰ 2027-01-13 09:00 📅 2027-01-14 🔁 every week")
        #expect(task(line).advanced(now: at("2026-12-01"), calendar: calendar)!.contains("📅 2026-12-31"))
        #expect(task("- [ ] a 🔁 every day").advanced(now: at("2028-02-29"), calendar: calendar) == nil)
        #expect(
            task("- [x] a 📅 2027-01-01 🔁 every day").advanced(now: at("2027-01-01"), calendar: calendar)
                == nil)
    }

    @Test func twentyNinthOfFebruaryComesBackEveryLeapYear() {
        var line = "- [ ] a 📅 2028-02-29 🔁 every year"
        var days: [String] = []
        for _ in 0..<4 {
            let due = task(line).due!.written
            line = task(line).advanced(now: at(due), calendar: calendar)!
            days.append(task(line).due!.written)
        }
        #expect(days == ["2029-02-28", "2030-02-28", "2031-02-28", "2032-02-29"])
        let rule = Repeat.leapDayRule + " until 2040-01-01"
        #expect(Repeat.respelled(rule, for: Day("2029-02-28")!) == rule)
        #expect(Repeat.respelled(rule, for: Day("2028-02-28")!) == "every year until 2040-01-01")
        #expect(Repeat.respelled(rule, for: Day("2029-03-02")!) == "every year until 2040-01-01")
        #expect(
            Repeat.respelled("every month until 2040-01-01", for: Day("2027-01-31")!)
                == "every month on the last until 2040-01-01")
        #expect(Repeat.respelled("every year", for: Day("2028-02-29")!) == Repeat.leapDayRule)
    }

    @Test func alertsFollowTheOpenLinesAndNeverTheCopies() {
        let line = "- [ ] a ⏰ 2027-01-02 09:00"
        let id = TaskAlert.id(note: "n", line: line)
        let tasks = [
            item(line), item(line), item(line, note: "copy", path: "n (conflict 2027).md"),
            item("- [x] done ⏰ 2027-01-02 09:00"), item("- [ ] gone by ⏰ 2026-01-02 09:00"),
        ]
        let now = at("2027-01-01")
        let plan = TaskAlert.plan(tasks, allowed: true, now: now, calendar: calendar)
        // Two identical lines are two alerts, neither merged into the other nor actionable.
        #expect(plan.map(\.id) == [id, id + ":2"])
        #expect(plan.map(\.ambiguous) == [true, true])
        #expect(plan.map { TaskAlert.lineID($0.id) } == [id, id])
        #expect(plan.first?.fire == at("2027-01-02", 9 * 60))
        #expect(TaskAlert.plan(tasks, allowed: false, now: now, calendar: calendar).isEmpty)
        #expect(
            TaskAlert.plan(tasks, allowed: false, overrides: [id: true], now: now, calendar: calendar).count
                == 2)
        let later = at("2027-01-03")
        let snoozed = TaskAlert.plan(
            tasks, allowed: true, snoozed: [id: later.addingTimeInterval(600)], now: later, calendar: calendar
        )
        #expect(snoozed.map(\.id) == [id])
        // Two lines that read alike, and a task already done, are never acted on.
        #expect(TaskAlert.match(tasks, note: "n", id: TaskAlert.id(note: "n", line: line)) == nil)
        #expect(TaskAlert.match(tasks, note: "copy", id: TaskAlert.id(note: "copy", line: line)) != nil)
        let done = TaskAlert.id(note: "n", line: "- [x] done ⏰ 2027-01-02 09:00")
        #expect(TaskAlert.match(tasks, note: "n", id: done)?.task.done == true)
        #expect(Snooze.evening.date(after: at("2027-01-01", 20 * 60), calendar: calendar) == nil)
    }

    @Test func settingsNeverCountsAnUnscheduledReminderAsScheduled() {
        #expect(
            TaskAlert.coverage(scheduled: 3, total: 3, unread: false).hasPrefix(
                "Scheduled on this Mac: 3. Other"))
        #expect(TaskAlert.coverage(scheduled: 64, total: 90, unread: false).contains("64 of 90"))
        #expect(TaskAlert.coverage(scheduled: 0, total: 2, unread: true).contains("could not be read"))
    }

    @Test func theSharedTaskLinesReadAndWriteAsListed() throws {
        func bytes(_ text: String?) -> [UInt8]? { text.map { Array($0.utf8) } }
        for example in try TaskFixtures.load() {
            let read = try #require(TaskLine(example.line, number: 0), "\(example.name)")
            #expect(read.text == example.read.text && read.done == example.read.done, "\(example.name)")
            #expect(
                read.schedule == example.read.schedule && read.canSchedule == example.read.writable,
                "\(example.name)")
            for write in example.writes {
                let written = read.line(with: write.schedule.value)
                #expect(
                    bytes(written) == bytes(write.result), "\(example.name): \(write.result ?? "nothing")")
                guard let written else { continue }
                let again = task(written)
                #expect(again.schedule == write.schedule.value && again.text == read.text, "\(example.name)")
                #expect(again.line(with: write.schedule.value) == nil, "\(example.name)")
                if read.schedule == Schedule() {
                    // The last date gone, the tag is added before any trailing space (D-119).
                    let trail = String(example.line.reversed().prefix(while: \.isWhitespace).reversed())
                    let tagged =
                        TaskTag.marks(read.text)
                        ? example.line : String(example.line.dropLast(trail.count)) + " #task" + trail
                    #expect(bytes(again.line(with: Schedule())) == bytes(tagged), "\(example.name)")
                }
            }
            for complete in example.completes {
                let parts = complete.now.split(separator: " ")
                let now = at(String(parts[0]), TaskLine.minutes(parts[1])!)
                #expect(
                    bytes(read.advanced(now: now, calendar: calendar)) == bytes(complete.result),
                    "\(example.name)")
                #expect(item(example.line).canCheck(now: now, calendar: calendar) || complete.result == nil)
            }
        }
    }

    @Test func clearingOneFieldKeepsTheOthers() {
        let plain = "- [ ] a  "
        let full = Schedule(
            due: Day("2026-12-25"), dueMinutes: 17 * 60,
            reminder: Moment(day: Day("2026-12-24")!, minutes: 9 * 60),
            repeats: "every week")
        let written = task(task(plain).line(with: full)!)
        var noTime = full
        var noReminder = full
        var noRepeat = full
        var noDue = full
        noTime.dueMinutes = nil
        noReminder.reminder = nil
        noRepeat.repeats = nil
        (noDue.due, noDue.dueMinutes, noDue.repeats) = (nil, nil, nil)
        for next in [noTime, noReminder, noRepeat, noDue] {
            #expect(task(written.line(with: next)!).schedule == next)
        }
        #expect(written.line(with: Schedule()) == "- [ ] a #task  ")
    }

    @Test func repeatsKeepTheirClockTimeThroughDaylightSaving() {
        let toronto = Day.calendar(TimeZone(identifier: "America/Toronto")!)
        // 02:30 does not happen on 14 March 2027, and 01:30 happens twice on 7 November.
        for (from, to) in [
            ("2027-03-13 02:30", "2027-03-14 02:30"), ("2027-11-06 01:30", "2027-11-07 01:30"),
        ] {
            let day = String(from.prefix(10))
            let line = "- [ ] a ⏰ \(from) 📅 \(day) 🔁 every day"
            let now = Day(day)!.date(minutes: 12 * 60, toronto)!
            let moved = task(line).advanced(now: now, calendar: toronto)!
            #expect(moved == "- [ ] a ⏰ \(to) 📅 \(to.prefix(10)) 🔁 every day")
            let alerts = TaskAlert.plan([item(moved)], allowed: true, now: now, calendar: toronto)
            #expect(alerts.count == 1)
            #expect(alerts.first.map { Day($0.fire, toronto) } == Day(String(to.prefix(10))))
        }
    }
}

/// fixtures/tasks/lines.json, shared with the editor tests and, later, the other apps.
private struct TaskFixtures: Decodable {
    struct Fields: Decodable {
        var due: String?, dueTime: String?, reminder: String?, repeats: String?
        var value: Schedule {
            let moment = reminder.map { $0.split(separator: " ") }.flatMap { parts in
                Day(parts[0]).map { Moment(day: $0, minutes: TaskLine.minutes(parts[1])!) }
            }
            return Schedule(
                due: due.flatMap { Day($0) }, dueMinutes: dueTime.flatMap { TaskLine.minutes($0) },
                reminder: moment,
                repeats: repeats)
        }
    }
    struct Reading: Decodable {
        var text: String, done: Bool, writable: Bool
        var due: String?, dueTime: String?, reminder: String?, repeats: String?
        var schedule: Schedule {
            Fields(due: due, dueTime: dueTime, reminder: reminder, repeats: repeats).value
        }
    }
    struct Write: Decodable {
        var schedule: Fields
        var result: String?
    }
    struct Complete: Decodable {
        var now: String
        var result: String?
    }
    struct Case: Decodable {
        var name: String, line: String
        var read: Reading
        var writes: [Write]
        var completes: [Complete]
    }
    var cases: [Case]

    static func load(file: String = #filePath) throws -> [Case] {
        var root = URL(fileURLWithPath: file)
        // apps/macos/Tests/<this file>
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let data = try Data(contentsOf: root.appendingPathComponent("fixtures/tasks/lines.json"))
        return try JSONDecoder().decode(TaskFixtures.self, from: data).cases
    }
}

/// Dates changed in the note that is open, through the page fake that keeps the page's own rule (D-119).
@MainActor
struct OpenNoteScheduleTests {
    private func open(_ line: String) async -> (Rig, NoteTask) {
        let rig = Rig()
        rig.note("a", body: line + "\nafter\n")
        await rig.model.openNote("a")
        return (rig, NoteTask(noteID: "a", title: "Note a", path: "a.md", task: TaskLine(line, number: 3)!))
    }

    private func text(_ line: String) -> String { "---\nid: a\n---\n" + line + "\nafter\n" }

    @Test(arguments: [
        "- [ ] Call 📅 2099-01-02", "  > - [ ] Call ⏰ 2099-01-02 09:00 📅 2099-01-03 🔁 every week  ",
    ])
    func clearingTheLastDateKeepsTheTaskAndUndoRestoresTheLine(line: String) async throws {
        let (rig, item) = await open(line)
        let cleared = try #require(item.task.line(with: Schedule()))
        #expect(await rig.model.schedule(item, Schedule()))
        #expect(rig.store.notes["a"]?.text == text(cleared))
        #expect(cleared.contains("Call #task"))
        rig.model.notice = Notice(
            kind: .info, title: "t", message: "", undo: .task(note: "a", before: line, after: cleared))
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == text(line))
    }

    @Test func clearingOneOfTwoDatesAddsNoTag() async {
        let (rig, item) = await open("- [ ] Call ⏰ 2099-01-02 09:00 📅 2099-01-03")
        #expect(await rig.model.schedule(item, Schedule(due: Day("2099-01-03"))))
        #expect(rig.store.notes["a"]?.text == text("- [ ] Call 📅 2099-01-03"))
    }

    @Test func aTaggedLineGetsNoSecondTag() async {
        let (rig, item) = await open("- [ ] Call #task 📅 2099-01-02")
        #expect(await rig.model.schedule(item, Schedule()))
        #expect(rig.store.notes["a"]?.text == text("- [ ] Call #task"))
    }
}

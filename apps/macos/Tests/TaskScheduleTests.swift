import Foundation
import Testing

@testable import CommonplaceNotes

private let calendar = Day.calendar(TimeZone(identifier: "UTC")!)
private func at(_ day: String, _ minutes: Int = 8 * 60) -> Date { Day(day)!.date(minutes: minutes, calendar)! }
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
        #expect(task(written!).line(with: Schedule()) == line)
        #expect(task(line).line(with: Schedule()) == nil)
    }

    @Test func aLineThatCannotBeRewrittenSafelyIsLeftAlone() {
        let due = Schedule(due: Day("2026-12-25"))
        for line in [
            "- [ ] a 📅 2026-12-25 ⏫", "- [ ] a 📅 2026-12-24 📅 2026-12-26", "- [ ] a ^block", "- [x] a ✅ 2026-12-01",
        ] {
            #expect(task(line).line(with: due) == nil)
        }
        #expect(task("- [ ] a").line(with: Schedule(repeats: "every day")) == nil)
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
        let thirtieth = task("- [ ] a 📅 2027-01-30 🔁 every month").advanced(now: at("2027-01-30"), calendar: calendar)!
        #expect(task(thirtieth).advanced(now: at("2027-02-28"), calendar: calendar)!.contains("2027-03-30"))
    }

    @Test func aLateOrEarlyCompletionKeepsTheScheduleAndTheReminderDistance() {
        let line = "- [ ] a ⏰ 2026-12-23 09:00 📅 2026-12-24 🔁 every week"
        #expect(task(line).advanced(now: at("2027-01-07"), calendar: calendar)
            == "- [ ] a ⏰ 2027-01-13 09:00 📅 2027-01-14 🔁 every week")
        #expect(task(line).advanced(now: at("2026-12-01"), calendar: calendar)!.contains("📅 2026-12-31"))
        #expect(task("- [ ] a 📅 2028-02-29 🔁 every year").advanced(now: at("2028-02-29"), calendar: calendar) == nil)
        #expect(task("- [ ] a 🔁 every day").advanced(now: at("2028-02-29"), calendar: calendar) == nil)
        #expect(task("- [x] a 📅 2027-01-01 🔁 every day").advanced(now: at("2027-01-01"), calendar: calendar) == nil)
    }

    @Test func repeatingTasksStayInTheirNoteWhileDatesAreNotWritten() {
        let repeating = item("- [ ] a 📅 2027-01-01 🔁 every day")
        #expect(!repeating.canCheck(writingDates: false, now: at("2027-01-01"), calendar: calendar))
        #expect(repeating.canCheck(writingDates: true, now: at("2027-01-01"), calendar: calendar))
        #expect(item("- [ ] a").canCheck(writingDates: false))
        #expect(!AppConfig.writesTaskDates)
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
        #expect(plan.map(\.id) == [id])
        #expect(plan.first?.fire == at("2027-01-02", 9 * 60))
        #expect(TaskAlert.plan(tasks, allowed: false, now: now, calendar: calendar).isEmpty)
        #expect(TaskAlert.plan(tasks, allowed: false, overrides: [id: true], now: now, calendar: calendar).count == 1)
        let later = at("2027-01-03")
        let snoozed = TaskAlert.plan(
            tasks, allowed: true, snoozed: [id: later.addingTimeInterval(600)], now: later, calendar: calendar)
        #expect(snoozed.map(\.id) == [id])
        // Two lines that read alike, and a task already done, are never acted on.
        #expect(TaskAlert.match(tasks, note: "n", id: TaskAlert.id(note: "n", line: line)) == nil)
        #expect(TaskAlert.match(tasks, note: "copy", id: TaskAlert.id(note: "copy", line: line)) != nil)
        let done = TaskAlert.id(note: "n", line: "- [x] done ⏰ 2027-01-02 09:00")
        #expect(TaskAlert.match(tasks, note: "n", id: done)?.task.done == true)
        #expect(Snooze.evening.date(after: at("2027-01-01", 20 * 60), calendar: calendar) == nil)
    }
}

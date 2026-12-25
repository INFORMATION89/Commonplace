import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor struct TasksTests {
    private let calendar = Day.calendar(TimeZone(identifier: "America/Toronto")!)
    private func task(_ line: String) -> TaskLine { TaskLine(line, number: 0)! }
    private func day(_ text: String) -> Day { Day(text)! }

    @Test func theListChecksOnlyTheNamedLineAndSaves() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Call\n- [ ] Water 🔁 every week 📅 2026-12-25\n")
        await rig.model.start()
        let call = NoteTask(
            noteID: "a", title: "Note a", path: "a.md", task: TaskLine("- [ ] Call", number: 3)!)
        await rig.model.setTask(call, done: true)
        #expect(
            rig.store.notes["a"]?.text
                == "---\nid: a\n---\n- [x] Call\n- [ ] Water 🔁 every week 📅 2026-12-25\n")
        // The line is no longer what the list showed: nothing changes and the person is told.
        await rig.model.setTask(call, done: true)
        #expect(rig.model.notice?.title == "Check this task in its note")
        let repeating = NoteTask(
            noteID: "a", title: "Note a", path: "a.md",
            task: TaskLine("- [ ] Water 🔁 every week 📅 2026-12-25", number: 4)!)
        #expect(repeating.canCheck(now: day("2026-12-25").date(minutes: 0, calendar)!, calendar: calendar))
    }

    @Test func aSecondClickWhileTheFirstRunsIsIgnored() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Call\n")
        await rig.model.start()
        let call = NoteTask(
            noteID: "a", title: "Note a", path: "a.md", task: TaskLine("- [ ] Call", number: 3)!)
        let shown = rig.model.messages.showing
        async let first: Void = rig.model.setTask(call, done: true)
        async let second: Void = rig.model.setTask(call, done: true)
        _ = await (first, second)
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\n- [x] Call\n")
        // One message in all, the tick's own: the dropped click raises none, not even one replaced since.
        #expect(rig.model.messages.showing == shown + 1)
        #expect(rig.model.notice?.title == "Task completed")
    }

    @Test func aRepeatAdvancesOnceAndOnlyFromTheLineThatWasRead() async {
        let line = "- [ ] Water 📅 2099-01-01 🔁 every week"
        let next = "- [ ] Water 📅 2099-01-08 🔁 every week"
        let rig = Rig()
        rig.note("a", body: line + "\n- [ ] Call")
        await rig.model.start()
        let water = NoteTask(noteID: "a", title: "Note a", path: "a.md", task: TaskLine(line, number: 3)!)
        async let first: Void = rig.model.setTask(water, done: true)
        async let second: Void = rig.model.setTask(water, done: true)
        _ = await (first, second)
        let once = "---\nid: a\n---\n\(next)\n- [ ] Call"
        #expect(rig.store.notes["a"]?.text == once)
        // A click on the row as it was, after the first has finished, changes nothing.
        await rig.model.setTask(water, done: true)
        #expect(rig.store.notes["a"]?.text == once)
        #expect(await rig.model.schedule(water, Schedule(due: day("2099-02-01"))) == false)
        #expect(rig.store.notes["a"]?.text == once)
        #expect(rig.model.notice?.title == "Check this task in its note")
    }

    @Test func aCompletedRepeatIsUndoneOnlyWhileItsLineReadsAsItWasLeft() async {
        // Markers in another order, so the earlier line is not one the app would write itself.
        let line = "- [ ] Water 🔁 every week 📅 2099-01-01"
        let rig = Rig()
        rig.note("a", body: line + "\n- [ ] Call")
        await rig.model.start()
        var rewritten: [[String]] = []
        rig.model.taskRewritten = { rewritten.append([$0, $1]) }
        let water = NoteTask(noteID: "a", title: "Note a", path: "a.md", task: TaskLine(line, number: 3)!)
        await rig.model.setTask(water, done: true)
        #expect(rig.model.notice?.title == "Moved to the next date")
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\n\(line)\n- [ ] Call")
        #expect(rewritten.count == 2 && rewritten[1] == Array(rewritten[0].reversed()))

        await rig.model.setTask(water, done: true)
        let offered = rig.model.notice
        let next = TaskLine("- [ ] Water 📅 2099-01-08 🔁 every week", number: 3)!
        #expect(
            await rig.model.schedule(
                NoteTask(noteID: "a", title: "Note a", path: "a.md", task: next),
                Schedule(due: day("2099-03-01"))))
        rig.model.notice = offered
        let changed = rig.store.notes["a"]?.text
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == changed)
        #expect(rig.model.notice?.title == "Check this task in its note")
    }

    @Test func theLastOccurrenceStaysCompletedAndCanBeUndone() async {
        let line = "- [ ] Water 📅 2099-01-01 🔁 every week until 2099-01-05"
        let rig = Rig()
        rig.note("a", body: line)
        await rig.model.start()
        let water = NoteTask(noteID: "a", title: "Note a", path: "a.md", task: TaskLine(line, number: 3)!)
        await rig.model.setTask(water, done: true)
        #expect(
            rig.store.notes["a"]?.text == "---\nid: a\n---\n"
                + line.replacingOccurrences(of: "[ ]", with: "[x]"))
        #expect(rig.model.notice?.title == "Completed the last occurrence")
        await rig.model.undoLast()
        #expect(rig.store.notes["a"]?.text == "---\nid: a\n---\n" + line)
    }

    @Test func theEditorsRequestCompletesLikeTheListAndOnlyWhenCurrent() async {
        let line = "- [ ] Water 📅 2099-01-01 🔁 every week"
        let odd = "- [ ] Odd 📅 2099-01-01 🔁 every fortnight"
        let rig = Rig()
        rig.note("a", body: line + "\n" + odd)
        await rig.model.start()
        await rig.model.openNote("a")
        let original = rig.store.notes["a"]?.text
        let session = rig.page.session ?? ""
        rig.page.waitingRequest = "1"
        await rig.model.completeFromPage(
            session: "old", revision: rig.page.revision, line: 3, text: line, request: "1")
        rig.page.waitingRequest = "1"
        await rig.model.completeFromPage(
            session: session, revision: rig.page.revision + 1, line: 3, text: line, request: "1")
        #expect(rig.model.notice?.title == "Check this task in its note")
        rig.page.waitingRequest = "1"
        await rig.model.completeFromPage(
            session: session, revision: rig.page.revision, line: 4, text: odd, request: "1")
        #expect(rig.model.notice?.title == "Change this task in its note")
        #expect(rig.store.notes["a"]?.text == original)
        rig.page.silentTaskEdit = true
        rig.page.waitingRequest = "1"
        await rig.model.completeFromPage(
            session: session, revision: rig.page.revision, line: 3, text: line, request: "1")
        #expect(rig.store.notes["a"]?.text == original)
        rig.page.silentTaskEdit = false
        rig.page.waitingRequest = "1"
        await rig.model.completeFromPage(
            session: session, revision: rig.page.revision, line: 3, text: line, request: "1")
        #expect(
            rig.store.notes["a"]?.text
                == original?.replacingOccurrences(
                    of: "2099-01-01 🔁 every week", with: "2099-01-08 🔁 every week"))
    }

    @Test func savingASchedulePutsItOnItsLineAlone() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Call\n- [ ] Ring  ")
        await rig.model.start()
        let call = NoteTask(
            noteID: "a", title: "Note a", path: "a.md", task: TaskLine("- [ ] Call", number: 3)!)
        #expect(await rig.model.schedule(call, Schedule(due: day("2026-12-25"), repeats: "every week")))
        #expect(
            rig.store.notes["a"]?.text
                == "---\nid: a\n---\n- [ ] Call 📅 2026-12-25 🔁 every week\n- [ ] Ring  ")
    }

    @Test func anUnansweredChangeDoesNotClaimNothingChanged() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Call\n")
        await rig.model.start()
        rig.page.silentTaskEdit = true
        let call = NoteTask(
            noteID: "a", title: "Note a", path: "a.md", task: TaskLine("- [ ] Call", number: 3)!)
        await rig.model.setTask(call, done: true)
        #expect(rig.model.notice?.message.contains("may or may not") == true)
    }

    @Test func aRewrittenLineCarriesThisDevicesChoice() async {
        let rig = Rig()
        rig.note("a", body: "- [ ] Call\n")
        await rig.model.start()
        var moves: [[String]] = []
        rig.model.taskRewritten = { moves.append([$0, $1]) }
        let call = NoteTask(
            noteID: "a", title: "Note a", path: "a.md", task: TaskLine("- [ ] Call", number: 3)!)
        await rig.model.setTask(call, done: true)
        #expect(
            moves == [
                [TaskAlert.id(note: "a", line: "- [ ] Call"), TaskAlert.id(note: "a", line: "- [x] Call")]
            ])
    }

    @Test func aNotificationKeepsNoNoteTextAndFindsItsTaskByTheNote() {
        func item(_ line: String, _ number: Int) -> NoteTask {
            NoteTask(noteID: "a", title: "Note a", path: "a.md", task: TaskLine(line, number: number)!)
        }
        let id = TaskAlert.id(note: "a", line: "- [ ] Call")
        let info = TaskAlert.userInfo(note: "a", path: "Secret plan.md")
        #expect(Set(info.keys) == ["note", "path"] && info["note"] == "a")
        #expect(info["path"]?.contains("Secret") == false && !id.contains("Call"))
        let one = item("- [ ] Call", 1)
        #expect(TaskAlert.match([one, item("- [ ] Ring", 2)], note: "a", id: id)?.task.number == 1)
        #expect(TaskAlert.match([one, item("- [ ] Call", 2)], note: "a", id: id) == nil)
        #expect(TaskAlert.match([item("- [ ] Ring", 2)], note: "a", id: id) == nil)
        #expect(TaskAlert.match([one], note: "b", id: id) == nil)
    }

    @Test func theDeviceChoiceMovesPrunesAndClearsAndMonthlyIsRespelled() {
        let call = NoteTask(
            noteID: "a", title: "Note a", path: "a.md", task: TaskLine("- [ ] Call", number: 1)!)
        let id = TaskAlert.id(note: "a", line: "- [ ] Call")
        #expect(TaskAlert.moved([id: true], from: id, to: "new") == [id: true, "new": true])
        #expect(TaskAlert.moved([:], from: id, to: "new") == [:])
        #expect(TaskAlert.pruned([id: false, "gone": true], tasks: [call]) == [id: false])
        #expect(TaskAlert.pruned(["gone": true], tasks: [call], keeping: ["gone"]) == ["gone": true])
        for choice in [Alerting.device, .on, .off] { #expect(Alerting(choice.stored) == choice) }
        #expect(Alerting.device.stored == nil)
        #expect(
            Repeat.respelled("every month on the last", for: Day(year: 2027, month: 1, day: 15))
                == "every month")
        #expect(
            Repeat.respelled("every month", for: Day(year: 2027, month: 1, day: 31))
                == "every month on the last")
        #expect(Repeat.respelled("every week", for: Day(year: 2027, month: 1, day: 31)) == "every week")
    }

    @Test func theAgreedLineIsRead() {
        let read = task("- [ ] Send booking details (due 17:00) ⏰ 2026-12-24 09:00 📅 2026-12-25 🔁 every week")
        #expect(read.text == "Send booking details" && !read.done)
        #expect(read.due == day("2026-12-25") && read.dueMinutes == 17 * 60)
        #expect(read.reminder == Moment(day: day("2026-12-24"), minutes: 9 * 60))
        #expect(read.repeats == "every week")
        #expect(task("* [x] Done 📅 2026-12-25 ✅ 2026-12-26").done)
    }

    @Test func anythingElseIsOrdinaryText() {
        #expect(task("- [ ] Call (due 17:00)").text == "Call (due 17:00)")
        #expect(task("- [ ] Call (by 17:00) 📅 2026-12-25").text == "Call (by 17:00)")
        for line in ["A 📅 2026-02-30", "A 📅 2026-12-25 📅 2026-12-26", "A 📅 2026-12-25 then more", "A ⏰ soon"]
        {
            let read = task("- [ ] " + line)
            #expect(read.text == line && read.due == nil && read.reminder == nil)
        }
        #expect(TaskLine("Buy [ ] milk", number: 0) == nil)
    }

    @Test func codeAndFrontMatterHoldNoTasks() {
        let note = "---\n- [ ] no\n---\n- [ ] yes\r\n```\n- [ ] no\n```\n  1. [ ] also"
        #expect(TaskLine.all(in: note).map(\.text) == ["yes", "also"])
        #expect(TaskLine.all(in: note).map(\.number) == [3, 7])
    }

    @Test func fencesCloseOnlyWithTheirOwnKindAndLength() {
        for (open, close) in [("````", "````"), ("~~~~", "~~~~~~")] {
            let note = "\(open)\n- [ ] no\n```\n~~~\n- [ ] no\n\(close)\n- [ ] yes"
            #expect(TaskLine.all(in: note).map(\.text) == ["yes"])
        }
        #expect(TaskLine.all(in: "```swift\n- [ ] no\n```` \n- [ ] yes").map(\.text) == ["yes"])
    }

    @Test func indentedQuotedAndSubtaskBoxesAreRead() {
        let note =
            "- [ ] parent 🔁 every week 📅 2026-12-25\n    - [ ] child\n\t- [x] other\n> - [ ] quoted\n> ```\n> - [ ] no\n> ```\n\ntext\n\n    - [ ] code"
        #expect(TaskLine.all(in: note).map(\.text) == ["parent", "child", "other", "quoted"])
        #expect(TaskLine("> - [ ] quoted", number: 0)?.checked(true) == "> - [x] quoted")
    }

    @Test func repeatsKeepTheirDayThroughShortMonths() {
        let last = Repeat("every month on the last")!
        #expect(last.next(after: day("2026-01-31")) == day("2026-02-28"))
        #expect(last.next(after: day("2026-02-28")) == day("2026-03-31"))
        let thirtieth = Repeat("every month on the 30th")!
        #expect(thirtieth.next(after: day("2028-01-30")) == day("2028-02-29"))
        #expect(thirtieth.next(after: day("2028-02-29")) == day("2028-03-30"))
        #expect(Repeat.yearly.next(after: day("2028-02-29")) == day("2029-02-28"))
        #expect(Repeat.weekly.next(after: day("2026-12-28")) == day("2027-01-04"))
        #expect(Repeat.daily.next(after: day("2026-03-07")) == day("2026-03-08"))
        #expect(Repeat("every fortnight") == nil)
    }

    @Test func tasksAreGroupedByDeadlineOnce() {
        let now = day("2026-12-21").date(minutes: 12 * 60, calendar)!
        let lines = [
            "late 📅 2026-12-20", "this morning (due 09:00) 📅 2026-12-21", "all day 📅 2026-12-21",
            "soon ⏰ 2026-12-20 09:00 📅 2026-12-25", "someday ⏰ 2026-12-30 09:00",
        ]
        let tasks = lines.enumerated().map {
            NoteTask(
                noteID: "n", title: "Trip", path: "Trip.md",
                task: TaskLine("- [ ] " + $0.element, number: $0.offset)!)
        }
        let all = TaskGroup.sections(tasks, pastReminders: false, now: now, calendar: calendar)
        #expect(all.map(\.group) == [.overdue, .today, .upcoming, .noDeadline])
        #expect(
            all.map { $0.tasks.map(\.task.text) } == [
                ["late", "this morning"], ["all day"], ["soon"], ["someday"],
            ])
        let past = TaskGroup.sections(tasks, pastReminders: true, now: now, calendar: calendar)
        #expect(past.flatMap { $0.tasks.map(\.task.text) } == ["soon"])
    }

    @Test func onlyScheduledCheckboxesAreListed() {
        let now = day("2026-12-21").date(minutes: 12 * 60, calendar)!
        let lines = [
            "- [ ] plain", "- [x] plain done", "- [x] plain stamped ✅ 2026-12-20", "- [ ] dated 📅 2026-12-22",
            "- [x] dated done 📅 2026-12-19", "- [ ] reminded ⏰ 2026-12-30 09:00",
            "- [ ] repeating 🔁 every week",
            "- [ ] no such day 📅 2026-02-30",
        ]
        let tasks = lines.enumerated().map {
            NoteTask(
                noteID: "n", title: "Trip", path: "Trip.md", task: TaskLine($0.element, number: $0.offset)!)
        }
        let listed = TaskGroup.sections(tasks, pastReminders: false, now: now, calendar: calendar)
            .flatMap { $0.tasks.map(\.task.number) }
        #expect(listed.sorted() == [3, 4, 5, 6, 7])
        // Search does not bring a plain checkbox back.
        #expect(
            TaskGroup.sections(tasks, query: "plain", pastReminders: false, now: now, calendar: calendar)
                .isEmpty)
        #expect(
            TaskGroup.sections(tasks, query: "remind", pastReminders: false, now: now, calendar: calendar)
                .flatMap { $0.tasks.map(\.task.number) } == [5])
        // The lines themselves are only read.
        #expect(tasks.map(\.task.line) == lines)
    }
}

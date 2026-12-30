import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

private func day(_ text: String) -> Day { Day(text)! }

private func calendar(first: Int = 1, locale: String = "en_US") -> Calendar {
    var calendar = Day.calendar(TimeZone(identifier: "UTC")!)
    calendar.locale = Locale(identifier: locale)
    calendar.firstWeekday = first
    return calendar
}

private func noon(_ text: String) -> Date { day(text).date(minutes: 12 * 60, calendar())! }

private func item(_ line: String, _ number: Int, note: String = "n") -> NoteTask {
    NoteTask(noteID: note, title: "Note", path: "Note.md", task: TaskLine(line, number: number)!)
}

struct TaskDateChoiceTests {
    private func offered(_ today: String, _ calendar: Calendar) -> [DueChoice: Day] {
        Dictionary(
            uniqueKeysWithValues: DueChoice.offered(now: noon(today), calendar: calendar).map {
                ($0.choice, $0.day)
            })
    }

    // 2026-12-23 is a Wednesday.
    @Test func theWeekendIsLeftOutWhenTodayOrTomorrowSaysIt() {
        #expect(offered("2026-12-23", calendar())[.weekend] == day("2026-12-26"))
        #expect(offered("2026-12-25", calendar())[.weekend] == nil)
        // On the Saturday itself the next one is a week away.
        #expect(offered("2026-12-26", calendar())[.weekend] == day("2027-01-02"))
    }

    @Test func nextWeekStartsOnThePersonsFirstWeekday() {
        #expect(offered("2026-12-23", calendar(first: 1))[.nextWeek] == day("2026-12-27"))
        #expect(offered("2026-12-23", calendar(first: 2, locale: "en_GB"))[.nextWeek] == day("2026-12-28"))
        #expect(offered("2026-12-27", calendar(first: 2, locale: "en_GB"))[.nextWeek] == day("2026-12-28"))
    }

    @Test func theChoicesCrossAMonthAndAYear() {
        #expect(offered("2026-12-31", calendar())[.tomorrow] == day("2027-01-01"))
        #expect(offered("2027-02-28", calendar())[.tomorrow] == day("2027-03-01"))
    }

    @Test func aReminderIsNeverOfferedInThePast() {
        let names = { (minutes: Int) in
            ReminderChoice.offered(minutes: minutes, now: noon("2026-12-23"), calendar: calendar()).map(
                \.name)
        }
        #expect(names(9 * 60) == ["Tomorrow", "Next Week"])
        #expect(names(12 * 60) == ["Tomorrow", "Next Week"])
        #expect(names(13 * 60) == ["Today", "Tomorrow", "Next Week"])
    }

    @Test func aNewDateKeepsTheTimeAndReminderAndNoDateTakesTheRepeat() {
        let moment = Moment(day: day("2027-01-01"), minutes: 540)
        let old = Schedule(
            due: day("2027-01-31"), dueMinutes: 600, reminder: moment,
            repeats: "every month on the last until 2027-02-28")
        #expect(
            old.due(on: day("2027-03-15"))
                == Schedule(
                    due: day("2027-03-15"), dueMinutes: 600, reminder: moment,
                    repeats: "every month until 2027-02-28"))
        #expect(old.due(on: nil) == Schedule(reminder: moment))
        #expect(old.due(on: day("2027-01-31")) == old)
    }

    @Test(arguments: ["every week", "every month", "every year"])
    func theLastDayStaysWhenTheDueDayPassesItAndCompletingIsFinal(rule: String) {
        let old = Schedule(due: day("2027-01-10"), repeats: "\(rule) until 2027-02-01")
        let past = old.due(on: day("2027-03-10"))
        #expect(past.until == day("2027-02-01"))
        let line = "- [ ] Water 📅 2027-03-10 🔁 \(past.repeats ?? "")"
        let done = TaskLine(line, number: 1)?.completion(now: noon("2027-01-01"), calendar: calendar())
        #expect(done == "- [x]" + line.dropFirst(5))
        #expect(past.due(on: day("2027-01-20")) == Schedule(due: day("2027-01-20"), repeats: old.repeats))
    }

    @Test func choosingAnotherRuleKeepsAPassedLastDay() {
        let past = Schedule(due: day("2027-03-10"), repeats: "every week until 2027-02-01")
        #expect(
            past.repeating("every month", today: day("2027-01-01")).repeats == "every month until 2027-02-01")
        let undated = Schedule(repeats: "every week until 2027-02-01").repeating(
            "every day", today: day("2027-03-10"))
        #expect(undated == Schedule(due: day("2027-03-10"), repeats: "every day until 2027-02-01"))
    }

    @Test func choosingARepeatWithNoDateMakesItDueToday() {
        let today = day("2026-12-23")
        #expect(
            Schedule().repeating("every week", today: today) == Schedule(due: today, repeats: "every week"))
        #expect(Schedule().repeating("", today: today) == Schedule())
        let ending = Schedule(due: today, repeats: "every day until 2027-01-05")
        #expect(ending.repeating("every week", today: today).repeats == "every week until 2027-01-05")
        #expect(ending.repeating("every day", today: today) == ending)
        #expect(ending.repeating("", today: today) == Schedule(due: today))
    }

    @Test func aRuleWrittenByHandStaysListed() {
        let listed = Repeat.choices(current: "every fortnight", due: day("2026-12-23"))
        #expect(listed.last?.name == "As written: every fortnight")
        #expect(
            Repeat.choices(current: "every week", due: day("2026-12-23")).map(\.name) == [
                "Never", "Daily", "Weekly", "Monthly", "Yearly",
            ])
    }

    @Test func theDatePanelCarriesTheReminderThrough() {
        let moment = Moment(day: day("2027-01-01"), minutes: 540)
        let old = Schedule(due: day("2027-01-02"), reminder: moment)
        #expect(
            old.takingDate(from: Schedule(due: day("2027-02-01"), dueMinutes: 60))
                == Schedule(
                    due: day("2027-02-01"), dueMinutes: 60, reminder: moment))
    }
}

struct TaskHoldTests {
    private let now = noon("2026-12-23")

    private func shown(_ tasks: [NoteTask], _ holds: [TaskHold], view: TaskView = .all) -> [String] {
        TaskGroup.sections(
            tasks, view: view, pastReminders: false, holds: holds, now: now, calendar: calendar()
        )
        .flatMap { section in
            section.tasks.map { "\(section.group.rawValue): \($0.task.title) \($0.task.done)" }
        }
    }

    @Test func aTickedRowKeepsItsPlaceUntilItIsLetGo() {
        let late = item("- [ ] Late 📅 2026-12-01", 1)
        let other = item("- [ ] Now 📅 2026-12-23", 2)
        let hold = TaskHold(late, now: now, calendar: calendar())!
        let after = [item(hold.after, 1), other]
        #expect(shown(after, [hold]) == ["Overdue: Late true", "Today: Now false"])
        #expect(shown(after, []) == ["Today: Now false", "Completed: Late true"])
        #expect(shown(after, [hold], view: .today) == ["Overdue: Late true", "Today: Now false"])
        #expect(shown(after, [], view: .today) == ["Today: Now false"])
    }

    @Test func aMovedLineIsFollowedAndAnotherTaskIsNeverTakenForIt() {
        let ticked = item("- [ ] Call 📅 2026-12-23", 1)
        let hold = TaskHold(ticked, now: now, calendar: calendar())!
        // The line moved down and another task took its number.
        let moved = [item("- [x] Other 📅 2026-12-23", 1), item(hold.after, 4)]
        #expect(TaskHold.places([hold], in: moved) == ["n:4": ticked.task])
        // Two lines read the same and neither is where the tick was: neither is held.
        let twins = [item(hold.after, 4), item(hold.after, 5)]
        #expect(TaskHold.places([hold], in: twins).isEmpty)
        // The line changed again, or is only in another note.
        #expect(TaskHold.places([hold], in: [item("- [x] Calls 📅 2026-12-23", 1)]).isEmpty)
        #expect(TaskHold.places([hold], in: [item(hold.after, 1, note: "m")]).isEmpty)
    }

    @Test func aRepeatThatMovesOnIsNotHeldAndItsLastOccurrenceIs() {
        let moving = item("- [ ] Water 📅 2026-12-23 🔁 every week", 1)
        let last = item("- [ ] Water 📅 2026-12-23 🔁 every week until 2026-12-24", 2)
        #expect(TaskHold(moving, now: now, calendar: calendar()) == nil)
        #expect(TaskHold(last, now: now, calendar: calendar()) != nil)
    }
}

@MainActor struct TaskDraftTests {
    private let today = day("2026-12-23")

    @Test func theViewGivesTheDate() {
        #expect(TaskDraft(view: .today, today: today).schedule.due == today)
        #expect(TaskDraft(view: .upcoming, today: today).schedule.due == day("2026-12-24"))
        #expect(TaskDraft(view: .all, today: today).schedule == Schedule())
    }

    @Test func aTaskOutsideTheViewSaysWhereItWent() {
        #expect(TaskView.today.elsewhere(due: nil, today: today) == .all)
        #expect(TaskView.today.elsewhere(due: day("2027-01-01"), today: today) == .upcoming)
        #expect(TaskView.today.elsewhere(due: today, today: today) == nil)
        #expect(TaskView.upcoming.elsewhere(due: today, today: today) == .today)
        #expect(TaskView.all.elsewhere(due: nil, today: today) == nil)
    }

    @Test func newTaskShowsTasksWithARowAndLeavesTheNoteOpen() async {
        let rig = Rig()
        rig.note("a", body: "Words")
        await rig.model.start()
        await rig.model.openNote("a")
        await rig.model.startTask()
        #expect(rig.model.showingTasks)
        #expect(rig.model.taskDraft != nil)
        #expect(rig.model.openID == "a")
    }

    @Test func anEmptyRowGoesAwayAndWordsAreAddedOnce() async {
        let rig = Rig()
        rig.note("a", body: "Words")
        await rig.model.start()
        await rig.model.startTask()
        #expect(await rig.model.addDraft() == nil)
        #expect(rig.model.taskDraft == nil)

        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.target = "a"
        async let first = rig.model.addDraft()
        async let second = rig.model.addDraft()
        let results = await [first, second]
        #expect(results.compactMap { $0 } == [.added])
        #expect(rig.model.taskDraft == nil)
        #expect(rig.store.notes["a"]?.text.components(separatedBy: "Call").count == 2)
    }

    @Test func wordsThatCouldNotBeAddedStayAndHoldTheQuitOnce() async {
        let rig = Rig()
        rig.note("a", body: "Words")
        await rig.model.start()
        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.target = "gone"
        #expect(await rig.model.prepareToQuit() == false)
        #expect(rig.model.taskDraft?.text == "Call")
        #expect(rig.model.notice?.title == "The new task was not added")
        #expect(await rig.model.prepareToQuit())
    }

    @Test func quittingAddsWhatWasTyped() async {
        let rig = Rig()
        rig.note("a", body: "Words")
        await rig.model.start()
        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.target = "a"
        #expect(await rig.model.prepareToQuit())
        #expect(rig.model.taskDraft == nil)
        #expect(rig.store.notes["a"]?.text.contains("- [ ] Call #task") == true)
    }

    @Test func aReminderThatHasPassedIsNotWritten() async {
        let rig = Rig()
        rig.note("a", body: "Words")
        await rig.model.start()
        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.schedule.reminder = Moment(day: day("2000-01-01"), minutes: 0)
        #expect(await rig.model.addDraft() == .notAdded("Choose a reminder time in the future."))
        #expect(rig.model.taskDraft?.text == "Call")
    }
}

@Suite struct TaskStepTests {
    @Test func upAndDownOpenTheNeighbourAndStopAtTheEnds() {
        let shown = ["a", "b", "c"]
        #expect(TaskStep.next(from: "b", by: 1, in: shown) == "c")
        #expect(TaskStep.next(from: "b", by: -1, in: shown) == "a")
        #expect(TaskStep.next(from: "c", by: 1, in: shown) == "c")
        #expect(TaskStep.next(from: "a", by: -1, in: shown) == "a")
    }

    @Test func withNoneShownOpenItStartsFromTheNearEnd() {
        #expect(TaskStep.next(from: nil, by: 1, in: ["a", "b"]) == "a")
        #expect(TaskStep.next(from: nil, by: -1, in: ["a", "b"]) == "b")
        #expect(TaskStep.next(from: "gone", by: 1, in: ["a", "b"]) == "a")
        #expect(TaskStep.next(from: "a", by: 1, in: []) == nil)
    }
}

@MainActor struct TaskRowSafetyTests {
    private func listed(_ body: String) async -> Rig {
        let rig = Rig()
        rig.note("a", body: body)
        await rig.model.start()
        await rig.model.showTasks()
        return rig
    }

    private func text(_ rig: Rig) -> String { rig.store.notes["a"]?.text ?? "" }

    @Test func theNewTaskHoldsTheQuitOnceEvenWithANoteOpen() async {
        let rig = await listed("Words\n")
        await rig.model.openNote("a")
        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.target = "gone"
        #expect(await rig.model.prepareToQuit() == false)
        #expect(await rig.model.prepareToQuit())
        rig.model.taskDraft?.text = "Call again"
        #expect(await rig.model.prepareToQuit() == false)
    }

    @Test func aMovedLineIsFollowedOnlyWhenItIsCertain() {
        let a = item("- [ ] A #task", 1)
        let b = item("- [ ] B #task", 2)
        let shifted = [item("- [ ] New #task", 1), item("- [ ] A #task", 2), item("- [ ] B #task", 3)]
        #expect(a.followed(from: [a, b], to: shifted, written: nil) == shifted[1])
        #expect(a.followed(from: [a, b], to: [b], written: nil) == nil)
        let twins = [item("- [ ] A #task", 1), item("- [ ] A #task", 2)]
        #expect(twins[1].followed(from: twins, to: twins, written: nil) == twins[1])
        let pushed = [item("- [ ] A #task", 2), item("- [ ] A #task", 3)]
        #expect(twins[1].followed(from: twins, to: pushed, written: nil) == nil)
        let renamed = [item("- [ ] C #task", 1), b]
        #expect(a.followed(from: [a, b], to: renamed, written: "- [ ] C #task") == renamed[0])
        #expect(a.followed(from: [a, b], to: renamed, written: nil) == nil)
    }

    @Test func theClickedLineGivesDateItemsOnlyForAnOpenTaskOfThisOpening() async {
        let rig = await listed("- [ ] A 📅 2027-01-05\n")
        await rig.model.openNote("a")
        let session = rig.page.session!
        #expect(
            rig.model.schedulableTaskLine(session: session, line: 3, text: "- [ ] A 📅 2027-01-05")?.task
                .number == 3)
        #expect(rig.model.schedulableTaskLine(session: "old", line: 3, text: "- [ ] A 📅 2027-01-05") == nil)
        #expect(rig.model.schedulableTaskLine(session: session, line: 3, text: "- [x] A 📅 2027-01-05") == nil)
        #expect(rig.model.schedulableTaskLine(session: session, line: 3, text: "words") == nil)
    }

    @Test func theOpenRowStaysThroughTheAppsOwnEdits() async throws {
        let rig = await listed("- [ ] A #task\n")
        rig.model.openedTask = rig.model.tasks.first
        #expect(await rig.model.renameTask(rig.model.tasks[0], to: "B"))
        #expect(rig.model.openedTask?.task.title == "B")
        var next = rig.model.tasks[0].task.schedule
        next.due = day("2027-01-05")
        #expect(await rig.model.schedule(rig.model.tasks[0], next))
        #expect(rig.model.openedTask?.task.due == day("2027-01-05"))
    }

    @Test func aSecondRenameKeepsTheFirstWords() async {
        let rig = await listed("- [ ] A #task\n- [ ] B #task\n")
        let (a, b) = (rig.model.tasks[0], rig.model.tasks[1])
        rig.model.beginRename(a)
        rig.model.taskRenames[a.id]?.typed = "First"
        rig.model.beginRename(b)
        rig.model.taskRenames[b.id]?.typed = "Second"
        #expect(await rig.model.commitRename(a.id))
        #expect(rig.model.taskRenames[b.id]?.typed == "Second")
        #expect(await rig.model.prepareToQuit())
        #expect(text(rig).contains("- [ ] First #task\n- [ ] Second #task"))
        #expect(rig.model.taskRenames.isEmpty)
    }

    @Test func aRefusedTitleKeepsItsWordsAndHoldsTheQuitOnce() async {
        let rig = await listed("- [ ] A #task\n")
        let a = rig.model.tasks[0]
        rig.model.beginRename(a)
        rig.model.taskRenames[a.id]?.typed = "📅 no"
        #expect(await rig.model.commitRename(a.id) == false)
        #expect(rig.model.taskRenames[a.id]?.typed == "📅 no")
        #expect(await rig.model.prepareToQuit() == false)
        #expect(await rig.model.prepareToQuit())
    }

    @Test func aRepeatIsNotMovedOnTwiceAndUndoStillWorks() async {
        let rig = await listed("- [ ] Water 📅 2099-01-04 🔁 every week\n")
        let start = noon("2026-12-23")
        let first = rig.model.tasks[0]
        #expect(await rig.model.saveTask(first, done: true, settling: 2, now: start))
        let moved = rig.model.tasks[0]
        #expect(moved.task.line != first.task.line)
        #expect(rig.model.ignoresTick(moved, done: true, now: start.addingTimeInterval(1)))
        #expect(!rig.model.ignoresTick(moved, done: true, now: start.addingTimeInterval(3)))
        await rig.model.undoLast()
        #expect(rig.model.tasks[0].task.line == first.task.line)
        #expect(!rig.model.ignoresTick(rig.model.tasks[0], done: true, now: start.addingTimeInterval(1)))
    }

    @Test func quittingDuringAnAddWaitsForItAndAddsOnce() async {
        let rig = await listed("Words\n")
        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.target = "a"
        async let added = rig.model.addDraft()
        // Changed while it is being added: the row still goes, so the words are not added again.
        async let changed: Void = { @MainActor in rig.model.taskDraft?.schedule.due = day("2027-01-05") }()
        async let quit = rig.model.prepareToQuit()
        _ = await (added, changed)
        #expect(await quit)
        #expect(rig.model.taskDraft == nil)
        #expect(text(rig).components(separatedBy: "Call").count == 2)
    }

    @Test(arguments: [false, true]) func aRenameDroppedByTheQuitHoldsItOnceWithItsWords(noteOpen: Bool) async
    {
        let rig = await listed("- [ ] A #task\n")
        if noteOpen {
            await rig.model.openNote("a")
            await rig.model.showTasks()
        }
        let a = rig.model.tasks[0]
        rig.model.beginRename(a)
        rig.model.taskRenames[a.id]?.typed = "Typed words"
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] A2 #task\n")
        #expect(await rig.model.prepareToQuit() == false)
        #expect(rig.model.notice?.message.contains("Typed words") == true)
        #expect(await rig.model.prepareToQuit())
    }

    @Test func aNoteThatCouldNotBeReadKeepsItsRenameAndOpenRow() async {
        let rig = await listed("- [ ] A #task\n- [ ] A #task\n")
        let second = rig.model.tasks[1]
        rig.model.openedTask = second
        rig.model.beginRename(second)
        rig.model.taskRenames[second.id]?.typed = "Typed"
        rig.store.changeOutside("a", text: text(rig))
        rig.store.broken = ["read"]
        await rig.model.refresh()
        #expect(rig.model.tasks.isEmpty)
        #expect(rig.model.taskRenames[second.id]?.typed == "Typed")
        rig.store.broken = []
        await rig.model.refresh()
        #expect(rig.model.tasks.count == 2)
        #expect(rig.model.taskRenames[second.id]?.typed == "Typed")
        #expect(rig.model.openedTask == second)
    }

    @Test func anOpenTitleStaysWithItsRenameWhenLinesShift() async throws {
        let rig = await listed("- [ ] A #task\n- [ ] B #task\n")
        let (a, b) = (rig.model.tasks[0], rig.model.tasks[1])
        rig.model.beginRename(a)
        rig.model.beginRename(b)
        let first = try #require(rig.model.taskRenames[a.id]?.key)
        let second = try #require(rig.model.taskRenames[b.id]?.key)
        rig.store.changeOutside(
            "a", text: text(rig).replacingOccurrences(of: "- [ ] A", with: "- [ ] New #task\n- [ ] A"))
        await rig.model.refresh()
        let tasks = rig.model.tasks
        // A has taken the id B had.
        #expect(tasks[1].id == b.id)
        #expect(rig.model.taskRenames.row(of: first) == tasks[1].id)
        #expect(rig.model.taskRenames.row(of: second) == tasks[2].id)
        let shown = rig.model.taskRenames.shown(in: tasks)
        #expect(shown[tasks[1].id]?.key == first)
        #expect(shown[tasks[0].id] == nil)
    }

    @Test func aSaveStillRunningIsNotTakenForTheRenameNowUnderItsRow() async throws {
        let rig = await listed("- [ ] A #task\n- [ ] B #task\n")
        rig.note("x")
        await rig.model.openNote("x")
        let (a, b) = (rig.model.tasks[0], rig.model.tasks[1])
        rig.model.beginRename(a)
        rig.model.taskRenames[a.id]?.typed = "First"
        rig.model.beginRename(b)
        rig.model.taskRenames[b.id]?.typed = "Second"
        let first = try #require(rig.model.taskRenames[a.id]?.key)
        // The queue is held, then held again once the refresh has moved the rows and before B is written.
        rig.page.holdNextTake = true
        let saving = Task { await rig.model.save() }
        await waitUntil { rig.page.isHolding }
        rig.store.changeOutside(
            "a", text: text(rig).replacingOccurrences(of: "- [ ] A", with: "- [ ] New #task\n- [ ] A"))
        let refreshing = Task { await rig.model.refresh() }
        await waitUntil { rig.model.waiting == 1 }
        let second = Task { await rig.model.commitRename(b.id) }
        await waitUntil { rig.model.waiting == 2 }
        rig.page.holdNextTake = true
        rig.page.release()
        await waitUntil { rig.page.isHolding }
        let row = try #require(rig.model.taskRenames.row(of: first))
        #expect(row == b.id)
        let left = Task { await rig.model.commitRename(row) }
        // It starts while B's save is still running. A count of waiting jobs would hang where it waits on that save.
        for _ in 0..<8 { await Task.yield() }
        rig.page.release()
        _ = await (saving.value, refreshing.value, second.value)
        #expect(await left.value)
        #expect(text(rig).contains("- [ ] First #task"))
        #expect(rig.model.taskRenames.row(of: first) == nil)
    }

    @Test func aRenameIsNotShownOverAnotherLine() {
        let a = item("- [ ] A #task", 1)
        let renames = [a.id: TaskRename(item: a, typed: "Typed")]
        #expect(renames.shown(in: [a])[a.id]?.typed == "Typed")
        #expect(renames.shown(in: [item("- [ ] B #task", 1)]).isEmpty)
    }

    @Test func renamesThatCannotBeToldApartAreDroppedWithEveryWord() async {
        let rig = await listed("- [ ] A #task\n- [ ] A #task\n")
        for (item, words) in zip(rig.model.tasks, ["First", "Second"]) {
            rig.model.beginRename(item)
            rig.model.taskRenames[item.id]?.typed = words
        }
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] A #task\n")
        await rig.model.refresh()
        #expect(rig.model.taskRenames.isEmpty)
        #expect(rig.model.notice?.message.contains("“First”") == true)
        #expect(rig.model.notice?.message.contains("“Second”") == true)
    }

    @Test func twoTasksGoneAtOnceAreBothQuoted() async {
        let rig = await listed("- [ ] A #task\n- [ ] B #task\n")
        for (item, words) in zip(rig.model.tasks, ["First", "Second"]) {
            rig.model.beginRename(item)
            rig.model.taskRenames[item.id]?.typed = words
        }
        rig.store.changeOutside("a", text: "---\nid: a\n---\nWords\n")
        await rig.model.refresh()
        #expect(rig.model.notice?.message.contains("“First”") == true)
        #expect(rig.model.notice?.message.contains("“Second”") == true)
    }

    @Test(arguments: ["a", "b"], [false, true])
    func aRenameDroppedByTheQuitsOwnAddHoldsIt(target: String, running: Bool) async {
        let rig = await listed("- [ ] A #task\n")
        rig.note("b", body: "Words\n")
        let a = rig.model.tasks[0]
        rig.model.beginRename(a)
        rig.model.taskRenames[a.id]?.typed = "Typed words"
        await rig.model.startTask()
        rig.model.taskDraft?.text = "Call"
        rig.model.taskDraft?.target = target
        rig.store.changeOutside("a", text: "---\nid: a\n---\n- [ ] A2 #task\n")
        // Started first, so it is under way but has written nothing when the quit begins.
        let add = running ? Task { await rig.model.addDraft() } : nil
        let quit = Task { await rig.model.prepareToQuit() }
        #expect(await quit.value == false)
        _ = await add?.value
        #expect(rig.model.notice?.message.contains("“Typed words”") == true)
        #expect(rig.model.taskDraft == nil)
        #expect(await rig.model.prepareToQuit())
    }

    @Test(arguments: [false, true]) func theAppsOwnEditOfATwinLeavesTheOtherAlone(tick: Bool) async {
        let rig = await listed("- [ ] A #task\n- [ ] A #task\n")
        let (first, second) = (rig.model.tasks[0], rig.model.tasks[1])
        rig.model.openedTask = second
        rig.model.beginRename(second)
        rig.model.taskRenames[second.id]?.typed = "Typed"
        if tick {
            #expect(await rig.model.saveTask(first, done: true))
        } else {
            var next = first.task.schedule
            next.due = day("2099-01-05")
            #expect(await rig.model.schedule(first, next))
        }
        #expect(rig.model.openedTask == second)
        #expect(rig.model.taskRenames[second.id]?.typed == "Typed")
    }

    @Test func aTickInTasksPastTheLastDayChecksTheBoxAndAddsNothing() async {
        let line = "- [ ] Water 📅 2099-03-10 🔁 every week until 2099-02-01"
        let rig = await listed(line + "\n")
        #expect(await rig.model.saveTask(rig.model.tasks[0], done: true))
        #expect(text(rig).hasSuffix("- [x]" + line.dropFirst(5) + "\n"))
        #expect(text(rig).components(separatedBy: "Water").count == 2)
    }
}

/// Moving a repeating task: only this one, or all future ones. January 2027 begins on a Friday; the 4th is a Monday.
struct RepeatMoveTests {
    private func read(_ line: String) -> TaskLine { TaskLine(line, number: 1)! }

    private func move(
        _ line: String, to: String, now: String = "2027-01-01", edit: (inout Schedule) -> Void = { _ in }
    ) -> RepeatMove? {
        let task = read(line)
        var edited = task.schedule.due(on: day(to))
        edit(&edited)
        guard case .ask(let move) = DateChange(task, to: edited, now: noon(now), calendar: calendar()) else {
            return nil
        }
        return move
    }

    /// What is written without asking.
    private func saved(_ line: String, to: String, edit: (inout Schedule) -> Void = { _ in }) -> String? {
        let task = read(line)
        var edited = task.schedule.due(on: day(to))
        edit(&edited)
        guard
            case .write(let next) = DateChange(
                task, to: edited, now: noon("2027-01-01"), calendar: calendar())
        else {
            return nil
        }
        return task.line(with: next)
    }

    @Test(arguments: [
        // Weekly: later, earlier, and past the following occurrence.
        (
            "2027-01-04", "every week", "2027-01-06", "every week on Monday", "2027-01-11", "every week",
            "2027-01-13"
        ),
        (
            "2027-01-11", "every week", "2027-01-08", "every week on Monday, moved from 2027-01-11",
            "2027-01-18", "every week",
            "2027-01-15"
        ),
        (
            "2027-01-04", "every week", "2027-01-14", "every week on Monday", "2027-01-18", "every week",
            "2027-01-21"
        ),
        (
            "2027-01-04", "every week on Monday", "2027-01-07", "every week on Monday", "2027-01-11",
            "every week on Thursday", "2027-01-14"
        ),
        // Monthly.
        (
            "2027-01-15", "every month", "2027-01-20", "every month on the 15th", "2027-02-15", "every month",
            "2027-02-20"
        ),
        (
            "2027-01-15", "every month", "2027-01-10", "every month on the 15th, moved from 2027-01-15",
            "2027-02-15",
            "every month", "2027-02-10"
        ),
        (
            "2027-01-15", "every month", "2027-02-20", "every month on the 15th", "2027-03-15", "every month",
            "2027-03-20"
        ),
        // Yearly.
        (
            "2027-03-03", "every year", "2027-03-10", "every March on the 3rd", "2028-03-03", "every year",
            "2028-03-10"
        ),
        (
            "2027-03-03", "every year", "2027-02-01", "every March on the 3rd, moved from 2027-03-03",
            "2028-03-03", "every year",
            "2028-02-01"
        ),
        (
            "2027-03-03", "every year", "2028-04-01", "every March on the 3rd", "2029-03-03", "every year",
            "2029-04-01"
        ),
        (
            "2027-03-22", "every March on the 22nd", "2027-04-01", "every March on the 22nd", "2028-03-22",
            "every April on the 1st", "2028-04-01"
        ),
        // Month end.
        (
            "2027-01-31", "every month on the last", "2027-01-30",
            "every month on the last, moved from 2027-01-31",
            "2027-02-28", "every month on the 30th", "2027-02-28"
        ),
        (
            "2027-04-30", "every month on the 30th", "2027-05-02", "every month on the 30th", "2027-05-30",
            "every month",
            "2027-06-02"
        ),
        // 29 February.
        (
            "2028-02-29", "every year", "2028-03-05", "every February on the 29th", "2029-02-28",
            "every year",
            "2029-03-05"
        ),
        (
            "2027-02-28", "every February on the 29th", "2027-02-10",
            "every February on the 29th, moved from 2027-02-28",
            "2028-02-29", "every year", "2028-02-10"
        ),
    ])
    func eachAnswerSpellsItsRuleAndShowsWhatFollows(
        from: String, rule: String, to: String, kept: String, keptNext: String, all: String, allNext: String
    ) throws {
        let line = "- [ ] Water 📅 \(from) 🔁 \(rule)"
        let asked = try #require(move(line, to: to))
        #expect(asked.only == Schedule(due: day(to), repeats: kept))
        #expect(asked.all == Schedule(due: day(to), repeats: all))
        #expect(asked.onlyNext == day(keptNext))
        #expect(asked.allNext == day(allNext))
        // Each answer is written, read back as written, and completing does what the question said.
        for (schedule, next) in [(asked.only, asked.onlyNext), (asked.all, asked.allNext)] {
            let written = try #require(read(line).line(with: schedule))
            #expect(read(written).schedule == schedule)
            let done = try #require(read(written).completion(now: noon("2027-01-01"), calendar: calendar()))
            #expect(read(done).due == next)
        }
    }

    @Test(arguments: [("2027-01-17", false), ("2027-01-18", true), ("2027-01-19", true)])
    func theLastDayStaysAndDecidesWhetherAnythingFollows(until: String, follows: Bool) throws {
        // Kept on Mondays, the 18th follows the 14th.
        let asked = try #require(move("- [ ] a 📅 2027-01-04 🔁 every week until \(until)", to: "2027-01-14"))
        #expect(asked.only.repeats == "every week on Monday until \(until)")
        #expect(asked.all.repeats == "every week until \(until)")
        #expect(asked.onlyNext == (follows ? day("2027-01-18") : nil))
        #expect(asked.allNext == nil)
    }

    @Test func bothAnswersBeingFinalIsStillAsked() {
        #expect(move("- [ ] a 📅 2027-01-25 🔁 every week until 2027-01-11", to: "2027-01-11") != nil)
    }

    @Test func anOverdueTaskStillGoesPastToday() throws {
        let asked = try #require(
            move("- [ ] a 📅 2027-01-04 🔁 every week", to: "2027-01-06", now: "2027-02-03"))
        #expect(asked.onlyNext == day("2027-02-08"))
        #expect(asked.allNext == day("2027-02-10"))
    }

    @Test func thereIsNothingToAskWhenBothAnswersMeanTheSame() {
        #expect(move("- [ ] a 📅 2027-01-04 🔁 every day", to: "2027-01-09") == nil)
        #expect(move("- [ ] a 📅 2027-01-04 🔁 every week", to: "2027-01-04") { $0.dueMinutes = 600 } == nil)
        #expect(move("- [ ] a 📅 2027-01-04 🔁 every week", to: "2027-01-18") == nil)
        #expect(move("- [ ] a 📅 2027-01-04", to: "2027-01-06") == nil)
        #expect(move("- [ ] a 📅 2027-01-04 🔁 every fortnight", to: "2027-01-06") == nil)
        // The rule changed in the same edit, or the date was taken away.
        #expect(
            move("- [ ] a 📅 2027-01-04 🔁 every week", to: "2027-01-06") { $0.repeats = "every month" } == nil)
        let task = read("- [ ] a 📅 2027-01-04 🔁 every week")
        let change = DateChange(
            task, to: task.schedule.due(on: nil), now: noon("2027-01-01"), calendar: calendar())
        guard case .write(let next) = change else {
            Issue.record("asked about a date taken away")
            return
        }
        #expect(next.due == nil)
    }

    @Test func aMoveThatKeepsTheRulesDaysKeepsItAsWritten() {
        #expect(
            saved("- [ ] a 📅 2027-01-05 🔁 every month on the 5th", to: "2027-02-05")
                == "- [ ] a 📅 2027-02-05 🔁 every month on the 5th")
        #expect(
            saved("- [ ] a 📅 2027-01-04 🔁 every week", to: "2027-01-18")
                == "- [ ] a 📅 2027-01-18 🔁 every week")
        // Earlier by a whole period is still a question, and All Future keeps the spelling.
        let asked = move("- [ ] a 📅 2027-03-05 🔁 every month on the 5th", to: "2027-01-05")
        #expect(asked?.all.repeats == "every month on the 5th")
        #expect(asked?.only.repeats == "every month on the 5th, moved from 2027-03-05")
        #expect(asked?.onlyNext == day("2027-04-05"))
        #expect(asked?.allNext == day("2027-02-05"))
    }

    @Test(arguments: [
        ("every week on Monday", "2027-01-06", "2027-01-04"),
        ("every month on the 15th", "2027-01-20", "2027-01-15"),
    ])
    func puttingAPostponedTaskBackAsksNothing(rule: String, from: String, to: String) {
        #expect(saved("- [ ] a 📅 \(from) 🔁 \(rule)", to: to) == "- [ ] a 📅 \(to) 🔁 \(rule)")
    }

    @Test func movingEarlierByExactlyOnePeriodStillAsks() throws {
        let asked = try #require(move("- [ ] a 📅 2027-01-11 🔁 every week on Monday", to: "2027-01-04"))
        #expect(asked.onlyNext == day("2027-01-18"))
        #expect(asked.allNext == day("2027-01-11"))
    }

    @Test func theFirstOriginalDayIsKeptUntilTheDateReachesIt() throws {
        let moved = "- [ ] a 📅 2027-01-10 🔁 every month on the 15th, moved from 2027-01-15"
        let again = try #require(move(moved, to: "2027-01-12"))
        #expect(again.only.repeats == "every month on the 15th, moved from 2027-01-15")
        #expect(again.all.repeats == "every month")
        #expect(again.onlyNext == day("2027-02-15"))
        #expect(saved(moved, to: "2027-01-15") == "- [ ] a 📅 2027-01-15 🔁 every month on the 15th")
        let later = try #require(move(moved, to: "2027-01-20"))
        #expect(later.only.repeats == "every month on the 15th")
        #expect(later.all.repeats == "every month")
        // A time, an end day or a reminder changes nothing about it; another repeat or none drops it.
        let task = read(moved)
        var timed = task.schedule
        (timed.dueMinutes, timed.repeats) = (600, "every month on the 15th")
        #expect(
            task.schedule.takingDate(from: timed).repeats == "every month on the 15th, moved from 2027-01-15")
        timed.repeats = "every month on the 15th until 2027-12-15"
        #expect(
            task.schedule.takingDate(from: timed).repeats
                == "every month on the 15th until 2027-12-15, moved from 2027-01-15")
        #expect(task.schedule.repeating("every week", today: day("2027-01-01")).repeats == "every week")
        #expect(task.schedule.repeating("", today: day("2027-01-01")).repeats == nil)
        #expect(task.schedule.rule == "every month on the 15th")
    }

    @Test func theFinalOccurrenceMovedEarlierEndsThere() throws {
        let line = "- [ ] a 📅 2027-01-15 🔁 every month on the 15th until 2027-01-15"
        let asked = try #require(move(line, to: "2027-01-10"))
        #expect(asked.onlyNext == nil)
        let written = try #require(read(line).line(with: asked.only))
        #expect(
            written
                == "- [ ] a 📅 2027-01-10 🔁 every month on the 15th until 2027-01-15, moved from 2027-01-15")
        #expect(
            read(written).completion(now: noon("2027-01-10"), calendar: calendar())
                == "- [x]" + written.dropFirst(5))
    }

    @Test func completingLateStillGoesPastTodayFromTheOriginalDay() {
        let line = "- [ ] a 📅 2027-01-10 🔁 every month on the 15th, moved from 2027-01-15"
        #expect(
            read(line).completion(now: noon("2027-03-20"), calendar: calendar())
                == "- [ ] a 📅 2027-04-15 🔁 every month on the 15th")
    }

    @Test(arguments: [
        // Same day as the date, the day before, and two days after; weekly and monthly, later and earlier.
        ("every week", "2027-01-11", "2027-01-11", "2027-01-13", "2027-01-13", "2027-01-18", "2027-01-18"),
        ("every week", "2027-01-11", "2027-01-10", "2027-01-08", "2027-01-07", "2027-01-18", "2027-01-17"),
        ("every month", "2027-01-15", "2027-01-17", "2027-01-20", "2027-01-22", "2027-02-15", "2027-02-17"),
        ("every month", "2027-01-15", "2027-01-14", "2027-01-10", "2027-01-09", "2027-02-15", "2027-02-14"),
    ])
    func theReminderMovesWithTheDateAndKeepsItsDistance(
        rule: String, from: String, reminder: String, to: String, moved: String, next: String,
        nextReminder: String
    ) throws {
        let line = "- [ ] a ⏰ \(reminder) 09:00 📅 \(from) 🔁 \(rule)"
        let asked = try #require(move(line, to: to))
        #expect(asked.movesReminder)
        #expect(asked.only.reminder == Moment(day: day(moved), minutes: 540))
        #expect(asked.all.reminder == Moment(day: day(moved), minutes: 540))
        let written = try #require(read(line).line(with: asked.only))
        let done = read(try #require(read(written).completion(now: noon("2027-01-01"), calendar: calendar())))
        #expect(done.due == day(next))
        #expect(done.reminder == Moment(day: day(nextReminder), minutes: 540))
    }

    @Test func aReminderSetInTheSameEditStaysAndADailyOneMovesUnasked() {
        let line = "- [ ] a ⏰ 2027-01-04 09:00 📅 2027-01-04 🔁 every week"
        let chosen = Moment(day: day("2027-01-05"), minutes: 600)
        let asked = move(line, to: "2027-01-06") { $0.reminder = chosen }
        #expect(asked?.only.reminder == chosen)
        #expect(asked?.all.reminder == chosen)
        #expect(asked?.movesReminder == false)
        #expect(
            saved("- [ ] a ⏰ 2027-01-04 09:00 📅 2027-01-04 🔁 every day", to: "2027-01-06")
                == "- [ ] a ⏰ 2027-01-06 09:00 📅 2027-01-06 🔁 every day")
    }

    @Test(arguments: [
        "every week, moved from 2027-02-30", "every week, moved from soon",
        "every week, moved from 2027-01-04",
        "every week, moved from 2027-01-01", "every week, moved from 2027-01-11 until 2027-03-01",
    ])
    func anOriginalDayThatMakesNoSenseLeavesTheLineAlone(rule: String) {
        let task = read("- [ ] a 📅 2027-01-04 🔁 \(rule)")
        #expect(!task.canSchedule)
        #expect(task.schedule.rule == rule)
        #expect(task.completion(now: noon("2027-01-01"), calendar: calendar()) == nil)
        #expect(move(task.line, to: "2027-01-02") == nil)
    }

    @Test func aRuleThatCannotBeReadIsLeftAlone() {
        for rule in [
            "every week on Funday", "every week on monday", "every February on the 30th",
            "every Marsh on the 3rd",
            "every April on the 31st",
        ] {
            #expect(Repeat(rule) == nil, "\(rule)")
            let task = read("- [ ] a 📅 2027-01-04 🔁 \(rule)")
            #expect(!task.canSchedule, "\(rule)")
            #expect(move(task.line, to: "2027-01-06") == nil, "\(rule)")
        }
    }

    @Test func theMenuShowsANamedRuleAsItsFrequency() {
        for (rule, name) in [
            ("every week on Monday", "Weekly"), ("every month on the 15th", "Monthly"),
            ("every March on the 3rd", "Yearly"),
        ] {
            let choices = Repeat.choices(current: rule, due: day("2027-01-06"))
            #expect(choices.map(\.name) == ["Never", "Daily", "Weekly", "Monthly", "Yearly"], "\(rule)")
            #expect(choices.first { $0.rule == rule }?.name == name)
        }
    }

    @Test func theDatePanelFollowsTheDayFromTheRuleAsWritten() {
        let old = Schedule(due: day("2027-01-07"), repeats: "every week on Monday")
        let moved = old.rule(old.rule, from: day("2027-01-07"), to: day("2027-01-08"))
        #expect(moved == "every week on Friday")
        #expect(old.rule(moved, from: day("2027-01-08"), to: day("2027-01-07")) == "every week on Monday")
        let yearly = Schedule(due: day("2027-03-01"), repeats: "every year")
        let leap = yearly.rule("every year", from: day("2027-03-01"), to: day("2028-02-29"))
        #expect(yearly.rule(leap, from: day("2028-02-29"), to: day("2028-03-05")) == "every year")
        // One the person picked follows the day.
        #expect(
            old.rule("every month", from: day("2027-01-07"), to: day("2027-01-31"))
                == "every month on the last")
    }

    @Test @MainActor func theKeptRuleIsWrittenAndUndoRestoresTheExactLine() async throws {
        let line = "- [ ] Water 🔁 every week 📅 2027-01-04  "
        let rig = Rig()
        rig.note("a", body: line + "\n")
        await rig.model.start()
        func text() -> String { rig.store.notes["a"]?.text ?? "" }
        let task = TaskLine(line, number: 3)!
        let asked = try #require(move(line, to: "2027-01-06"))
        let listedTask = NoteTask(noteID: "a", title: "Note a", path: "a.md", task: task)
        #expect(await rig.model.schedule(listedTask, asked.only))
        #expect(text().contains("- [ ] Water 📅 2027-01-06 🔁 every week on Monday  "))
        await rig.model.undoLast()
        #expect(text().contains(line))
    }
}

/// A rule with its end and first day written out is named by its frequency, never shown as stored.
@Test func aLongRepeatIsNamedByItsFrequency() throws {
    let item = try #require(
        TaskLine(
            "- [ ] Rent 📅 2027-01-31 🔁 every month on the 31st until 2027-03-01, moved from 2027-01-15",
            number: 0))
    #expect(TaskChipText.repetition(item.schedule, today: try #require(Day("2027-01-01"))) == "Monthly")
}

/// Hours and minutes, in the clock the locale asks for: never seconds.
@Test(arguments: [("en_US", "9:05"), ("en_GB", "09:05"), ("de_DE", "09:05"), ("en_US@hours=h23", "09:05")])
func aListedTimeHasNoSeconds(locale: String, shown: String) {
    let text = TaskChipText.time(
        day("2027-01-01"), minutes: 9 * 60 + 5, calendar: calendar(locale: locale),
        locale: Locale(identifier: locale))
    #expect(text.hasPrefix(shown))
    #expect(text.split(separator: ":").count == 2)
}

struct TaskLineFitTests {
    private let widths = TaskLineFit.Widths(
        due: 100, dueShort: 60, reminder: 80, repeats: nil, symbol: 16, note: 40, gap: 8)

    @Test func theLineGivesUpItsPartsInOrder() {
        let needed = TaskLineFit.order.map { widths.line($0) }
        #expect(needed == needed.sorted(by: >))
        for (fit, room) in zip(TaskLineFit.order, needed) {
            #expect(TaskLineFit.fitting(room, widths) == fit)
        }
        for (next, room) in zip(TaskLineFit.order.dropFirst(), needed) {
            #expect(TaskLineFit.fitting(room - 1, widths) == next)
        }
        #expect(TaskLineFit.fitting(0, widths) == TaskLineFit.order.last)
    }

    @Test func unsetButtonsAreTheLastToFold() {
        // Date, reminder, the unset repeat and "…", then without the repeat.
        let full: Double = 60 + 16 + 16 + 16 + 3 * 8
        #expect(widths.line(TaskLineFit(short: true)) == full)
        let folded: Double = 60 + 16 + 16 + 2 * 8
        #expect(widths.line(TaskLineFit(short: true, unset: false)) == folded)
    }

    @Test func eachPartIsShownAtTheWidthItWasCounted() {
        let all = widths.parts(TaskLineFit.order[0])
        #expect(all.map(\.part) == [.due, .reminder, .repeats, .more, .note])
        #expect(all.map(\.width) == [100, 80, 16, 16, 40])
        let narrow = widths.parts(TaskLineFit.order.last!)
        #expect(narrow.map(\.part) == [.due, .reminder, .more])
        #expect(narrow.map(\.width) == [60, 16, 16])
    }
}

struct TaskListLineTests {
    private let first = item("- [ ] one 📅 2026-12-20", 0)
    private let second = item("- [ ] two 📅 2026-12-24", 1)
    private let other = item("- [ ] three 📅 2026-12-24", 0, note: "m")
    private let finished = item("- [x] four", 2)

    private func lines(
        _ open: [(TaskGroup, [NoteTask])], expanded: Bool = false, drafted: TaskGroup? = nil,
        offersNew: Bool = true
    ) -> [TaskListLine] {
        TaskListLine.lines(
            open: open.map { (group: $0.0, tasks: $0.1) }, done: [finished], expanded: expanded,
            drafted: drafted,
            offersNew: offersNew, leads: false, all: [first, second, other, finished],
            now: noon("2026-12-24"), calendar: calendar())
    }

    @Test func theLinesRunFromTheGroupsToCompleted() {
        #expect(
            lines([(.overdue, [first]), (.today, [second])]).map(\.id)
                == ["h-Overdue", "t-n:0", "h-Today", "t-n:1", "new", "h-Completed"])
        #expect(
            lines([(.today, [second])], expanded: true, drafted: .today, offersNew: false).map(\.id)
                == ["h-Today", "t-n:1", "draft", "h-Completed", "t-n:2"])
    }

    @Test func aRowActsOnItsOwnTaskAndItsNotesTasks() {
        let rows = lines([(.overdue, [first]), (.today, [other])]).compactMap(\.row)
        #expect(rows.map(\.item) == [first, other])
        #expect(rows.map(\.siblings) == [[first, second, finished], [other]])
        #expect(rows.map(\.overdue) == [true, false])
    }

    @Test func aRowIsNotRedrawnForItsNotesOtherTasks() throws {
        let row = try #require(lines([(.today, [second])]).compactMap(\.row).first)
        var other = row
        other.siblings = [second]
        #expect(row.looks(like: other))
        other.overdue.toggle()
        #expect(!row.looks(like: other))
        #expect(!row.looks(like: nil))
    }

    @Test func aSwitchChangesOnlyTheRowsThatCameOrWent() {
        let old = lines([(.today, [second, other])]).map(\.id)
        let new = lines([(.today, [other])]).map(\.id)
        #expect(ListChange(from: old, to: new).steps == [.remove(1)])
    }
}

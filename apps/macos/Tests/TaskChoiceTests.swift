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
    Dictionary(uniqueKeysWithValues: DueChoice.offered(now: noon(today), calendar: calendar).map { ($0.choice, $0.day) })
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
      ReminderChoice.offered(minutes: minutes, now: noon("2026-12-23"), calendar: calendar()).map(\.name)
    }
    #expect(names(9 * 60) == ["Tomorrow", "Next Week"])
    #expect(names(12 * 60) == ["Tomorrow", "Next Week"])
    #expect(names(13 * 60) == ["Today", "Tomorrow", "Next Week"])
  }

  @Test func aNewDateKeepsTheTimeAndReminderAndNoDateTakesTheRepeat() {
    let moment = Moment(day: day("2027-01-01"), minutes: 540)
    let old = Schedule(due: day("2027-01-31"), dueMinutes: 600, reminder: moment, repeats: "every month on the last until 2027-02-28")
    #expect(old.due(on: day("2027-03-15")) == Schedule(
      due: day("2027-03-15"), dueMinutes: 600, reminder: moment, repeats: "every month until 2027-02-28"))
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
    #expect(past.repeating("every month", today: day("2027-01-01")).repeats == "every month until 2027-02-01")
    let undated = Schedule(repeats: "every week until 2027-02-01").repeating("every day", today: day("2027-03-10"))
    #expect(undated == Schedule(due: day("2027-03-10"), repeats: "every day until 2027-02-01"))
  }

  @Test func choosingARepeatWithNoDateMakesItDueToday() {
    let today = day("2026-12-23")
    #expect(Schedule().repeating("every week", today: today) == Schedule(due: today, repeats: "every week"))
    #expect(Schedule().repeating("", today: today) == Schedule())
    let ending = Schedule(due: today, repeats: "every day until 2027-01-05")
    #expect(ending.repeating("every week", today: today).repeats == "every week until 2027-01-05")
    #expect(ending.repeating("every day", today: today) == ending)
    #expect(ending.repeating("", today: today) == Schedule(due: today))
  }

  @Test func aRuleWrittenByHandStaysListed() {
    let listed = Repeat.choices(current: "every fortnight", due: day("2026-12-23"))
    #expect(listed.last?.name == "As written: every fortnight")
    #expect(Repeat.choices(current: "every week", due: day("2026-12-23")).map(\.name) == ["Never", "Daily", "Weekly", "Monthly", "Yearly"])
  }

  @Test func theDatePanelCarriesTheReminderThrough() {
    let moment = Moment(day: day("2027-01-01"), minutes: 540)
    let old = Schedule(due: day("2027-01-02"), reminder: moment)
    #expect(old.takingDate(from: Schedule(due: day("2027-02-01"), dueMinutes: 60)) == Schedule(
      due: day("2027-02-01"), dueMinutes: 60, reminder: moment))
  }
}

struct TaskHoldTests {
  private let now = noon("2026-12-23")

  private func shown(_ tasks: [NoteTask], _ holds: [TaskHold], view: TaskView = .all) -> [String] {
    TaskGroup.sections(tasks, view: view, pastReminders: false, holds: holds, now: now, calendar: calendar())
      .flatMap { section in section.tasks.map { "\(section.group.rawValue): \($0.task.title) \($0.task.done)" } }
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
    let a = item("- [ ] A #task", 1), b = item("- [ ] B #task", 2)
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

  @Test(arguments: [false, true]) func aRenameDroppedByTheQuitHoldsItOnceWithItsWords(noteOpen: Bool) async {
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

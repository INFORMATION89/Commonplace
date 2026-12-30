import SwiftUI

/// The tasks of the whole library in three lists. A click opens a row in place: chips set its dates, the title renames
/// on a double click and the box checks it. A new task is typed into the list itself.
struct TaskList: View {
  @Bindable var notes: NotesModel
  let focusNote: () -> Void
  /// Chosen in View Options.
  let pastReminders: Bool
  /// Before macOS 26 the header is above the list and a first row of room leads it; from macOS 26 the bar's padding gives that room.
  var leads = true
  /// False while another page covers the list, which stays built.
  var onScreen = true

  /// A delete that takes lines written under the task with it, waiting for the person's yes.
  private struct Removal {
    var item: NoteTask
    var shown: [NoteTask]
    var found: TaskRemoval
  }

  @State private var panel: TaskPanel?
  @State private var editing: TaskEditing?
  /// Ticked rows that have not moved yet, and the one wait that lets them all go.
  @State private var holds: [TaskHold] = []
  @State private var settle: Task<Void, Never>?
  @AppStorage(AppConfig.completedTasksKey) private var showsCompleted = false
  @AppStorage(AppConfig.showsCompletedKey) private var allowsCompleted = true
  @AppStorage(AppConfig.taskSortKey) private var sorting = TaskSorting.due.rawValue
  @AppStorage(AppConfig.taskSortReversedKey) private var reversed = false
  @State private var removal: Removal?

  var body: some View {
    let calendar = Day.choiceCalendar(), now = Date()
    let order = TaskOrder(sorting: TaskSorting(rawValue: sorting) ?? .due, reversed: reversed)
    let sections = TaskGroup.sections(
      notes.tasks, view: notes.taskView, query: notes.query, pastReminders: pastReminders, holds: holds,
      order: order, now: now, calendar: calendar)
    let drafted = notes.taskDraft.map {
      TaskGroup(due: $0.schedule.due, minutes: $0.schedule.dueMinutes, now: now, calendar: calendar)
    }
    let open = TaskGroup.adding(drafted, to: sections.filter { $0.group != .completed })
    let done = allowsCompleted ? sections.first { $0.group == .completed }?.tasks ?? [] : []
    let lines = TaskListLine.lines(
      open: open, done: done, expanded: showsCompleted, drafted: drafted, offersNew: notes.taskDraft == nil && !pastReminders,
      leads: leads, all: notes.tasks, now: now, calendar: calendar)
    let renames = notes.taskRenames.shown(in: lines.compactMap(\.row).map(\.item))
    return VStack(spacing: 0) {
      table(lines, renames: renames)
        // Up to the column's top under the header bar, as the note list is.
        .ignoresSafeArea(.container, edges: leads ? [] : .top)
        .overlay {
          if open.isEmpty, notes.taskDraft == nil, notes.tasksListed { empty }
        }
        .refading(notes.taskView)
    }
    .onChange(of: notes.taskView) { letGo() }
    .onChange(of: notes.query) { letGo() }
    .onChange(of: pastReminders) { letGo() }
    .onChange(of: onScreen, initial: true) { follow() }
    .onDisappear { leave() }
    .confirmationDialog(
      "Delete this task and what is under it?",
      isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
      titleVisibility: .visible, presenting: removal
    ) { asked in
      Button("Delete", role: .destructive) { Task { await delete(asked.item, shown: asked.shown, agreed: asked.found) } }
      Button("Cancel", role: .cancel) {}
    } message: { asked in
      let count = asked.found.nested
      Text("“\(asked.item.task.title)” has \(count) \(count == 1 ? "line" : "lines") under it, which \(count == 1 ? "is" : "are") deleted too.")
    }
  }

  private func table(_ lines: [TaskListLine], renames: [String: TaskRename]) -> some View {
    TaskTable(
      lines: lines, chosen: notes.taskSelection, renames: renames, editing: editing, panel: panel,
      key: "\(notes.taskView.rawValue)\n\(pastReminders)\n\(notes.query)", draftFocus: notes.draftFocus, onScreen: onScreen,
      reachesTop: !leads, actions: actions,
      // Its own view, with the keyboard state of the one new task.
      draft: { focusList in
        AnyView(TaskDraftRow(notes: notes, leave: { dismiss(); focusList() }, onScreen: onScreen))
      },
      panelContent: { asked in
        AnyView(ScheduleSheet.editing(asked.item, notes: notes, focus: asked.focus) { panel = nil })
      },
      panelClosed: { panel = nil })
  }

  private var actions: TaskTableActions {
    TaskTableActions(
      choose: { notes.openedTask = $0 }, dismiss: dismiss, open: open, rename: rename, check: check, schedule: schedule, set: set,
      remove: remove, canRename: canRename,
      menu: { menu($0.item, of: $0.siblings) },
      voiceOver: { edits($0.item) + [deletion($0.item, of: $0.siblings)] },
      typed: { key, text in
        if let id = notes.taskRenames.row(of: key) { notes.taskRenames[id]?.typed = text }
      },
      commit: { key in
        guard let id = notes.taskRenames.row(of: key) else { return true }
        let saved = await notes.commitRename(id)
        return saved || notes.taskRenames.row(of: key) == nil
      },
      cancelRename: { key in
        if let id = notes.taskRenames.row(of: key) { notes.taskRenames[id] = nil }
      },
      newTask: newTask, toggleCompleted: { showsCompleted.toggle() })
  }

  private func follow() {
    guard !onScreen else { return }
    leave()
    // With its date panel open the row does not hold the keyboard, so losing it would add nothing. Adding twice is
    // refused by the model.
    TaskDraftRow.add(notes, again: false)
  }

  /// Another page takes this one's place: nothing opened from the list stays up.
  private func leave() {
    letGo()
    panel = nil
    editing = nil
    removal = nil
  }

  /// A click on empty space, or Escape: nothing stays chosen.
  private func dismiss() { notes.openedTask = nil }

  private var empty: some View {
    let title = if !notes.query.isEmpty {
      "No tasks found"
    } else if pastReminders {
      "No past reminders"
    } else {
      switch notes.taskView {
      case .today: "Nothing due today"
      case .upcoming: "Nothing upcoming"
      case .all: "No open tasks"
      }
    }
    let explains = switch notes.taskView {
    case .today: "Tasks due today or overdue appear here."
    case .upcoming: "Tasks due after today appear here."
    case .all: "Checkboxes with a due date, reminder, repeat or #task appear here."
    }
    return ContentUnavailableView {
      Text(title).font(.headline)
    } description: {
      if notes.query.isEmpty, !pastReminders { Text(explains) }
    } actions: {
      if !notes.query.isEmpty {
        Button("Clear Search") { notes.search("") }
      } else if !pastReminders {
        Button("New Task") { newTask() }
      }
    }
  }

  private func open(_ item: NoteTask) {
    notes.openedTask = item
    Task { await notes.openTask(item); focusNote() }
  }

  // MARK: Completing

  /// The box is written at once; only the row waits before it moves.
  private func check(_ item: NoteTask) {
    guard item.canCheck() else { return }
    let done = !item.task.done
    guard !notes.ignoresTick(item, done: done) else { return }
    // Unticking keeps the hold until the line is back, so the row never leaves its place.
    let hold = done ? TaskHold(item, now: Date(), calendar: Day.calendar()) : nil
    if let hold {
      holds.removeAll { $0.noteID == hold.noteID && $0.number == hold.number }
      holds.append(hold)
    }
    if !holds.isEmpty { wait() }
    Task {
      if !(await notes.saveTask(item, done: done, settling: Timing.settle)), let hold { holds.removeAll { $0 == hold } }
    }
  }

  private func wait() {
    settle?.cancel()
    settle = Task {
      try? await Task.sleep(for: .seconds(Timing.settle))
      if !Task.isCancelled { holds = [] }
    }
  }

  private func letGo() {
    settle?.cancel()
    holds = []
  }

  // MARK: Dates and names

  private func canSchedule(_ item: NoteTask) -> Bool { !item.task.done && item.task.canSchedule }

  private func schedule(_ item: NoteTask, _ focus: ScheduleSheet.Focus) {
    guard canSchedule(item) else { return }
    notes.openedTask = item
    panel = TaskPanel(item: item, focus: focus)
  }

  private func set(_ item: NoteTask, _ next: Schedule) {
    guard canSchedule(item), next != item.task.schedule else { return }
    let choice = next.reminder == nil ? nil : ReminderCenter.shared.choice(for: item)
    ScheduleSheet.write(next, of: item, choice: choice, notes: notes)
  }

  private func canRename(_ item: NoteTask) -> Bool { item.task.head != nil && !item.task.editableTitle.isEmpty }

  private func rename(_ item: NoteTask) {
    guard canRename(item) else { return open(item) }
    notes.openedTask = item
    notes.beginRename(item)
    editing = TaskEditing(id: item.id, serial: (editing?.serial ?? 0) + 1)
  }

  // MARK: Deleting

  /// `item` and `all` come from the same moment: read now, `all` could hide that a twin has since gone.
  private func remove(_ item: NoteTask, of all: [NoteTask]) {
    let shown = all.filter { $0.noteID == item.noteID }
    Task { await delete(item, shown: shown) }
  }

  private func delete(_ item: NoteTask, shown: [NoteTask], agreed: TaskRemoval? = nil) async {
    // The reminder choices of what goes, to be put back with it.
    let going = agreed.map { found in
      shown.filter { (found.number..<found.number + found.lines).contains($0.task.number) }
    } ?? [item]
    let choices = going.map { ($0, ReminderCenter.shared.choice(for: $0)) }
    let result = await notes.deleteTask(item, shown: shown, agreed: agreed) { path in
      for (task, choice) in choices { ReminderCenter.shared.restore(choice, for: task, at: path) }
    }
    if case .hasNested(let found) = result { removal = Removal(item: item, shown: shown, found: found) }
  }

  private func menu(_ item: NoteTask, of all: [NoteTask]) -> [TaskMenuItem] {
    var items = edits(item)
    if canSchedule(item) {
      items.append(.divider)
      items += TaskOptions(schedule: item.task.schedule, set: { set(item, $0) }, custom: { schedule(item, $0) }).all
    }
    return items + [.divider, deletion(item, of: all)]
  }

  /// What VoiceOver's list of actions offers too, with `deletion`: no date menus.
  private func edits(_ item: NoteTask) -> [TaskMenuItem] {
    var items: [TaskMenuItem] = [.command("Open in Note") { open(item) }]
    if canRename(item) { items.append(.command("Rename") { rename(item) }) }
    if item.canCheck() { items.append(.command(item.task.done ? "Mark as Not Done" : "Mark as Done") { check(item) }) }
    return items
  }

  private func deletion(_ item: NoteTask, of all: [NoteTask]) -> TaskMenuItem {
    .command("Delete", destructive: true) { remove(item, of: all) }
  }

  // MARK: The new task

  private func newTask() { Task { await notes.startTask() } }
}

/// The Tasks list's three views, in the header bar under the search. All three stay visible while there is room; a narrow
/// column or larger text gets the standard pop-up menu, which shows the current view's full name. Same selection and label
/// either way. ViewThatFits takes the first that fits: the glass switch reports its real least width.
struct TaskViewSwitch: View {
  @Bindable var notes: NotesModel
  /// Chosen in View Options: past reminders have no views.
  let pastReminders: Bool
  /// The side margin of the header it belongs to.
  let inset: CGFloat

  var body: some View {
    ViewThatFits(in: .horizontal) {
      GlassSwitch(label: "Task list", options: TaskView.allCases.map { GlassSwitchOption(value: $0, name: $0.rawValue, text: $0.rawValue) },
        selection: notes.taskView) { view in notes.taskView = view }
      HStack(spacing: 0) {
        Picker("Task list", selection: $notes.taskView) {
          ForEach(TaskView.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .labelsHidden()
        .pickerStyle(.menu).fixedSize()
        Spacer(minLength: 0)
      }
    }
    .disabled(pastReminders)
    .padding(.horizontal, inset)
    .padding(.vertical, Metric.rowGap * 2)
  }
}

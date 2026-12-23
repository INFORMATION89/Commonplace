import AppKit
import SwiftUI

/// What can hold the keyboard: the list itself, a title being renamed, or a part of the new task's row.
enum TaskField: Hashable {
  case list, rename(String), draft, chip(Int)
  var inDraft: Bool {
    switch self {
    case .draft, .chip: true
    case .list, .rename: false
    }
  }
}

/// The tasks of the whole library in three lists. A click opens a row in place: chips set its dates, the title renames
/// on a double click and the box checks it. A new task is typed into the list itself.
struct TaskList: View {
  @Bindable var notes: NotesModel
  let focusNote: () -> Void
  /// Chosen in View Options.
  let pastReminders: Bool
  /// Before macOS 26 the header is above the list and a first row of room leads it; from macOS 26 the bar's padding gives that room.
  var leads = true

  /// The date panel that is open, by the row it belongs to.
  private struct Panel: Equatable {
    var row: String
    var focus: ScheduleSheet.Focus
    /// The task as it was when the panel opened: Save writes to that line or not at all. Nil for the new task.
    var item: NoteTask?
  }
  private static let draftRow = "draft"

  @FocusState private var field: TaskField?
  @State private var panel: Panel?
  /// Ticked rows that have not moved yet, and the one wait that lets them all go.
  @State private var holds: [TaskHold] = []
  @State private var settle: Task<Void, Never>?
  @AppStorage(AppConfig.completedTasksKey) private var showsCompleted = false
  /// The notes a new task can go into.
  @State private var targets: [(id: String, name: String)] = []
  /// What adding the new task needs to ask or say, and whether another row follows the answer.
  @State private var question: NotesModel.TaskAdded?
  @State private var another = false
  @State private var doubleClick = SecondClick()

  var body: some View {
    let calendar = Day.calendar()
    let sections = TaskGroup.sections(
      notes.tasks, view: notes.taskView, query: notes.query, pastReminders: pastReminders, holds: holds,
      now: Date(), calendar: calendar)
    let open = sections.filter { $0.group != .completed }
    let done = sections.first { $0.group == .completed }?.tasks ?? []
    let shown = open.flatMap(\.tasks) + (showsCompleted ? done : [])
    // Arrow keys move the open row at once; a click lets it unfold.
    let byKeys = NSApp.currentEvent?.type == .keyDown
    VStack(spacing: 0) {
      ScrollViewReader { scroll in
        // No List selection: the system would paint a fill behind the open row. A row opens from its own click and
        // Up and Down, and `notes.taskSelection` is the open task.
        List {
          if leads { LeadRoom() }
          ForEach(open, id: \.group) { section in
            Section {
              ForEach(section.tasks) { item in row(item, calendar: calendar) }
            } header: {
              // On the margin of the title and search field, as the note list's headings are.
              heading(section.group, count: section.tasks.count).padding(.leading, Metric.gap)
            }
          }
          if notes.taskDraft != nil {
            draftRow(calendar: calendar).id(Self.draftRow)
          } else if !pastReminders {
            Button { newTask() } label: { Label("New Task", systemImage: "plus") }
              .buttonStyle(.plain)
              .foregroundStyle(.secondary)
          }
          if !done.isEmpty {
            DisclosureGroup(isExpanded: $showsCompleted) {
              ForEach(done) { item in row(item, calendar: calendar) }
            } label: {
              heading(.completed, count: done.count).font(.headline)
            }
          }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .animation(byKeys ? nil : Motion.spring, value: notes.taskSelection)
        .animation(Motion.spring, value: notes.tasks)
        .animation(Motion.spring, value: holds)
        .animation(Motion.spring, value: notes.taskDraft == nil)
        // The list holds the keyboard itself. With a row open, that row shows where the person is; with none, the system
        // ring round the list does.
        .focusable()
        .focused($field, equals: .list)
        .focusEffectDisabled(notes.taskSelection != nil)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
          step(press.key == .upArrow ? -1 : 1, in: shown, scroll: scroll)
        }
        // A held key acts once: a repeating task must not move on twice.
        .onKeyPress(keys: [.return, .space, .escape, "d", "r"], phases: .down) { press in key(press, in: shown) }
        // The list is built again on coming back to Tasks: the chosen row is brought back into view.
        .onAppear { if let chosen = notes.taskSelection { scroll.scrollTo(chosen) } }
        .onChange(of: notes.draftFocus) {
          scroll.scrollTo(Self.draftRow)
          field = .draft
        }
      }
      .overlay {
        if open.isEmpty, notes.taskDraft == nil { empty }
      }
    }
    .onChange(of: field) { old, new in
      if case .rename(let id) = old, new != old { Task { await notes.commitRename(id) } }
      // Tab moves between the text and the chips: only leaving them all is leaving the row. Looked at a turn later,
      // so a move from one to another is not read as leaving. A panel or question holding the keyboard is not either.
      if old?.inDraft == true, new?.inDraft != true {
        // Only the row that was left: after Return the next one may already be here.
        let left = notes.taskDraft?.id
        Task { if notes.taskDraft?.id == left, field?.inDraft != true, panel == nil, question == nil { addDraft(again: false) } }
      }
    }
    .onChange(of: panel) { _, open in if open == nil, notes.taskDraft != nil { field = .draft } }
    .onChange(of: notes.taskView) { letGo() }
    .onChange(of: notes.query) { letGo() }
    .onChange(of: pastReminders) { letGo() }
    .onAppear { doubleClick.watch() }
    .onDisappear {
      letGo()
      doubleClick.stop()
    }
    .confirmationDialog(
      "New Task", isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } }),
      titleVisibility: .visible, presenting: question
    ) { asked in
      answers(asked)
    } message: { asked in
      Text(words(asked))
    }
  }

  /// A heading's words: the group and how many it holds, the number lighter.
  private func heading(_ group: TaskGroup, count: Int) -> some View {
    let overdue = group == .overdue
    let words = HeadingCount(title: group.rawValue, count: count)
    let word = Text(words.title).foregroundStyle(overdue ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
    let number = Text("\(HeadingCount.separator)\(words.count)").foregroundStyle(overdue ? AnyShapeStyle(Color.red.secondary) : AnyShapeStyle(.tertiary))
    return Text("\(word)\(number)")
      .accessibilityLabel(words.spoken(unit: ("task", "tasks")))
  }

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

  /// A title or the new task being typed keeps its own keys.
  private var keysAreTheLists: Bool { field == nil || field == .list }

  private func step(_ by: Int, in shown: [NoteTask], scroll: ScrollViewProxy) -> KeyPress.Result {
    guard keysAreTheLists, let id = TaskStep.next(from: notes.taskSelection, by: by, in: shown.map(\.id)) else { return .ignored }
    notes.openedTask = shown.first { $0.id == id }
    field = .list
    scroll.scrollTo(id)
    return .handled
  }

  /// A click opens the row and leaves the keyboard in the list, unless it is this row's title being typed.
  private func choose(_ item: NoteTask) {
    notes.openedTask = item
    if field != .rename(item.id) { field = .list }
  }

  private func key(_ press: KeyPress, in shown: [NoteTask]) -> KeyPress.Result {
    guard keysAreTheLists, let item = shown.first(where: { $0.id == notes.taskSelection }) else { return .ignored }
    switch press.key {
    case .escape: notes.openedTask = nil
    case .return: press.modifiers.contains(.command) ? open(item) : rename(item)
    case .space: check(item)
    case "d" where press.modifiers.isEmpty: schedule(item, .due)
    case "r" where press.modifiers.isEmpty: schedule(item, .reminder)
    default: return .ignored
    }
    return .handled
  }

  private func open(_ item: NoteTask) {
    notes.openedTask = item
    Task { await notes.openTask(item); focusNote() }
  }

  // MARK: Completing

  /// The box is written at once; only the row waits before it moves.
  private func check(_ item: NoteTask) {
    guard item.canCheck() else { return }
    if field == nil { field = .list }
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
    panel = Panel(row: item.id, focus: focus, item: item)
  }

  private func set(_ item: NoteTask, _ next: Schedule) {
    guard canSchedule(item), next != item.task.schedule else { return }
    let choice = next.reminder == nil ? nil : ReminderCenter.shared.choice(for: item)
    ScheduleSheet.write(next, of: item, choice: choice, notes: notes)
  }

  private func presented(_ row: String) -> Binding<Bool> {
    Binding(get: { panel?.row == row }, set: { if !$0, panel?.row == row { panel = nil } })
  }

  private func canRename(_ item: NoteTask) -> Bool { item.task.head != nil && !item.task.editableTitle.isEmpty }

  private func rename(_ item: NoteTask) {
    guard canRename(item) else { return open(item) }
    notes.openedTask = item
    notes.beginRename(item)
    // Moving the keyboard writes the title that was being typed, under its own row.
    field = .rename(item.id)
  }

  /// Return writes the title. A refused one takes the keyboard back, to be put right.
  private func submit(_ id: String) {
    Task {
      let saved = await notes.commitRename(id)
      // Not while another title is being typed.
      if !saved, field == .list, notes.taskRenames[id] != nil { field = .rename(id) }
    }
    field = .list
  }

  private func typed(_ id: String) -> Binding<String> {
    Binding(get: { notes.taskRenames[id]?.typed ?? "" }, set: { notes.taskRenames[id]?.typed = $0 })
  }

  // MARK: Rows

  private func row(_ item: NoteTask, calendar: Calendar) -> some View {
    let opened = notes.taskSelection == item.id
    let overdue = TaskGroup(item.task, now: Date(), calendar: calendar) == .overdue
    return HStack(alignment: .firstTextBaseline) {
      if item.canCheck() {
        Button { check(item) } label: { box(done: item.task.done) }
          .buttonStyle(.borderless)
          .accessibilityLabel(item.task.done ? "Uncheck \(item.task.title)" : "Check \(item.task.title)")
      } else if item.task.done {
        Image(systemName: "checkmark").accessibilityLabel("Completed")
      }
      VStack(alignment: .leading, spacing: opened ? Metric.gap : Metric.rowGap) {
        title(item)
        if opened {
          TaskChips(
            schedule: item.task.schedule, enabled: canSchedule(item), set: { set(item, $0) },
            custom: { schedule(item, $0) }
          ) {
            Button { open(item) } label: { Label(item.location, systemImage: "note.text").lineLimit(1) }
              .help("Open in Note")
          }
          .transition(.opacity)
        } else {
          line(item, overdue: overdue, calendar: calendar)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .contentShape(Rectangle())
    .onTapGesture { choose(item) }
    // The list's own ring is off while a row is open; the controls in a row keep theirs.
    .focusEffectDisabled(false)
    .popover(isPresented: presented(item.id), arrowEdge: .trailing) {
      if let asked = panel, let first = asked.item {
        ScheduleSheet.editing(first, notes: notes, focus: asked.focus) { panel = nil }
      }
    }
    .contextMenu { actions(item) }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(overdue ? "Overdue, \(item.task.title)" : item.task.title)
    .accessibilityAddTraits(opened ? .isSelected : [])
    .accessibilityAction { choose(item) }
    .accessibilityActions { actions(item) }
  }

  /// The editor's round check: a quiet ring, and an accent ring with a dot once done.
  private func box(done: Bool) -> some View {
    Image(systemName: done ? Metric.taskCheck.done : Metric.taskCheck.open)
      .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
      .contentTransition(.symbolEffect(.replace))
  }

  @ViewBuilder private func title(_ item: NoteTask) -> some View {
    if notes.taskRenames[item.id]?.item.task.line == item.task.line {
      TextField("Task title", text: typed(item.id))
        .textFieldStyle(.roundedBorder)
        .focused($field, equals: .rename(item.id))
        .onSubmit { submit(item.id) }
        .onExitCommand {
          notes.taskRenames[item.id] = nil
          field = .list
        }
    } else {
      Text(item.task.title)
        .strikethrough(item.task.done)
        .foregroundStyle(item.task.done ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        .multilineTextAlignment(.leading)
        .lineLimit(2)
        .help(canRename(item) ? "Double-click to rename" : "Double-click to open in the note")
        // Alongside the list's own click, so selecting never waits for a second one.
        .simultaneousGesture(TapGesture().onEnded { choose(item) })
        .simultaneousGesture(TapGesture(count: 2).onEnded { rename(item) })
    }
  }

  /// Date and source note, with a bell or repeat mark when set.
  private func line(_ item: NoteTask, overdue: Bool, calendar: Calendar) -> some View {
    let task = item.task
    let date = task.due.map { TaskDates.text($0, minutes: task.dueMinutes, calendar: calendar) }
      ?? (pastReminders ? task.reminder.map { TaskDates.text($0.day, minutes: $0.minutes, calendar: calendar) } : nil)
    return HStack(spacing: Metric.gap / 2) {
      if let date {
        Text(date)
          .foregroundStyle(overdue ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
          .simultaneousGesture(TapGesture().onEnded {
            choose(item)
            // The row opens under the pointer, so the second click of a double click is caught for the date.
            doubleClick.arm { schedule(item, .due) }
          })
        Text("·").accessibilityHidden(true)
      }
      Text(item.location).lineLimit(1)
      if task.reminder != nil { Image(systemName: "bell").accessibilityLabel("Reminder set") }
      if task.repeats != nil { Image(systemName: "repeat").accessibilityLabel("Repeats") }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
  }

  @ViewBuilder private func actions(_ item: NoteTask) -> some View {
    Button("Open in Note") { open(item) }
    if canRename(item) { Button("Rename") { rename(item) } }
    if item.canCheck() { Button(item.task.done ? "Mark as Not Done" : "Mark as Done") { check(item) } }
    if canSchedule(item) {
      Button("Set Due Date…") { schedule(item, .due) }
      Button("Set Reminder…") { schedule(item, .reminder) }
    }
  }

  // MARK: The new task

  private func newTask() { Task { await notes.startTask() } }

  private var draftText: Binding<String> {
    Binding(get: { notes.taskDraft?.text ?? "" }, set: { notes.taskDraft?.text = $0 })
  }

  private func draftRow(calendar: Calendar) -> some View {
    let draft = notes.taskDraft
    let note = targets.first { $0.id == draft?.target }?.name ?? NewTask.noteTitle
    return HStack(alignment: .firstTextBaseline) {
      box(done: false).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Metric.gap) {
        TextField("New task", text: draftText)
          .textFieldStyle(.plain)
          .focused($field, equals: .draft)
          .disabled(notes.draftAdding)
          .onSubmit { addDraft(again: true) }
        TaskChips(
          schedule: draft?.schedule ?? Schedule(), enabled: !notes.draftAdding, set: { notes.taskDraft?.schedule = $0 },
          custom: { panel = Panel(row: Self.draftRow, focus: $0) }, focus: $field
        ) {
          Menu {
            Toggle(NewTask.noteTitle, isOn: picked(nil))
            ForEach(targets, id: \.id) { target in Toggle(target.name, isOn: picked(target.id)) }
          } label: {
            Label(note, systemImage: "note.text").lineLimit(1)
          }
          .accessibilityLabel("Note, \(note)")
          .focused($field, equals: .chip(3))
          .disabled(notes.draftAdding)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .focusEffectDisabled(false)
    .onExitCommand {
      notes.taskDraft = nil
      field = .list
    }
    .popover(isPresented: presented(Self.draftRow), arrowEdge: .trailing) {
      if let focus = panel?.focus, let schedule = notes.taskDraft?.schedule {
        ScheduleSheet(original: schedule, focus: focus, alert: nil, close: { panel = nil }) { next, _ in
          notes.taskDraft?.schedule = next
        }
      }
    }
    .onAppear {
      targets = notes.taskTargets().map { meta in
        let place = NoteFolders(path: meta.path).line
        let name = meta.title.isEmpty ? AppConfig.untitledName : meta.title
        return (meta.id, place.isEmpty ? name : "\(name) — \(place)")
      }
      // A turn later: the field is not in the window yet.
      Task { field = .draft }
    }
  }

  private func picked(_ id: String?) -> Binding<Bool> {
    Binding(get: { notes.taskDraft?.target == id }, set: { _ in notes.taskDraft?.target = id })
  }

  /// Writes the typed task. `again` starts the next row for the same note.
  private func addDraft(again: Bool, using agreed: String? = nil) {
    guard let draft = notes.taskDraft else { return }
    let view = notes.taskView
    Task {
      guard let result = await notes.addDraft(using: agreed) else { return }
      switch result {
      case .added, .addedToCopy:
        if draft.schedule.reminder != nil {
          if UserDefaults.standard.bool(forKey: AppConfig.remindersKey.allowed) {
            await ReminderCenter.shared.askPermission()
          } else {
            ReminderCenter.shared.sync()
          }
        }
        // A copy made on the side has its own message in the window.
        guard result == .added else { return }
        if let other = view.elsewhere(due: draft.schedule.due, today: Day(Date(), Day.calendar())) {
          notes.notice = Notice(kind: .info, title: "Task added", message: "It is in \(other.rawValue).")
        }
        if again {
          await notes.startTask()
          notes.taskDraft?.target = draft.target
        }
      case .ask, .choose, .notAdded:
        another = again
        question = result
      }
    }
  }

  @ViewBuilder private func answers(_ asked: NotesModel.TaskAdded) -> some View {
    switch asked {
    case .ask(let note):
      Button("Add to “Tasks”") { addDraft(again: another, using: note) }
    case .choose(let named, let earlier):
      Button("Add to “\(named.path)”") { addDraft(again: another, using: named.id) }
      Button("Add to “\(earlier.path)”") { addDraft(again: another, using: earlier.id) }
    case .added, .addedToCopy, .notAdded:
      EmptyView()
    }
    if case .notAdded = asked {
      Button("OK", role: .cancel) { field = .draft }
    } else {
      Button("Cancel", role: .cancel) { field = .draft }
    }
  }

  private func words(_ asked: NotesModel.TaskAdded) -> String {
    switch asked {
    case .ask: "A note called “Tasks” already exists. Add new tasks to the end of it?"
    case .choose(let named, let earlier):
      "Two notes could take this task: “\(named.path)” and “\(earlier.path)”, used before. Which one?"
    case .notAdded(let why): "The task was not added. " + why
    case .added, .addedToCopy: ""
    }
  }
}

/// Catches the second click of a double click on something the first click replaced.
@MainActor private final class SecondClick {
  private var run: (() -> Void)?
  private var until = Date.distantPast
  private var monitor: Any?

  func arm(_ run: @escaping () -> Void) {
    self.run = run
    until = Date().addingTimeInterval(NSEvent.doubleClickInterval)
  }

  func watch() {
    guard monitor == nil else { return }
    monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
      let taken = MainActor.assumeIsolated { self?.take(clicks: event.clickCount) ?? false }
      return taken ? nil : event
    }
  }

  private func take(clicks: Int) -> Bool {
    defer { run = nil }
    guard clicks == 2, Date() <= until, let run else { return false }
    run()
    return true
  }

  func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    (monitor, run) = (nil, nil)
  }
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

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
  /// False while another page covers the list, which stays built.
  var onScreen = true

  /// The date panel that is open, by the row it belongs to.
  private struct Panel: Equatable {
    var row: String
    var focus: ScheduleSheet.Focus
    /// The task as it was when the panel opened: Save writes to that line or not at all. Nil for the new task.
    var item: NoteTask?
  }
  private static let draftRow = "draft"

  /// A delete that takes lines written under the task with it, waiting for the person's yes.
  private struct Removal {
    var item: NoteTask
    var shown: [NoteTask]
    var found: TaskRemoval
  }

  @FocusState private var field: TaskField?
  @State private var panel: Panel?
  /// Ticked rows that have not moved yet, and the one wait that lets them all go.
  @State private var holds: [TaskHold] = []
  @State private var settle: Task<Void, Never>?
  @AppStorage(AppConfig.completedTasksKey) private var showsCompleted = false
  @AppStorage(AppConfig.showsCompletedKey) private var allowsCompleted = true
  @AppStorage(AppConfig.taskSortKey) private var sorting = TaskSorting.due.rawValue
  @AppStorage(AppConfig.taskSortReversedKey) private var reversed = false
  /// The notes a new task can go into.
  @State private var targets: [(id: String, name: String)] = []
  @State private var removal: Removal?
  @State private var clicks = EmptyClick()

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
    let shown = open.flatMap(\.tasks) + (showsCompleted ? done : [])
    // Delete checks a task against its note's tasks as they were when the row or key was built.
    let all = notes.tasks
    let inNote = Dictionary(grouping: all, by: \.noteID)
    let today = Day(now, Day.calendar())
    VStack(spacing: 0) {
      ScrollViewReader { scroll in
        // No List selection: the system would paint its own fill. A row is chosen from its own click and Up and
        // Down, and `notes.taskSelection` is the chosen task.
        List {
          if leads { LeadRoom() }
          ForEach(open, id: \.group) { section in
            Section {
              ForEach(section.tasks) { item in line(item, among: inNote, today: today) }
              if drafted == section.group { draftRow(calendar: calendar).id(Self.draftRow) }
            } header: {
              heading(section.group, count: section.tasks.count)
            }
          }
          if notes.taskDraft == nil, !pastReminders {
            Button { newTask() } label: { Label("New Task", systemImage: "plus") }
              .buttonStyle(.plain)
              .foregroundStyle(.secondary)
              .listRowSeparator(.hidden)
          }
          if !done.isEmpty {
            Section {
              if showsCompleted { ForEach(done) { item in line(item, among: inNote, today: today) } }
            } header: {
              Button { showsCompleted.toggle() } label: {
                HStack(spacing: Metric.rowGap) {
                  heading(.completed, count: done.count).fixedSize(horizontal: true, vertical: false)
                  Image(systemName: showsCompleted ? "chevron.down" : "chevron.right").foregroundStyle(.tertiary)
                }
              }
              .buttonStyle(.plain)
              .accessibilityValue(showsCompleted ? "Expanded" : "Collapsed")
              // Open, the first row's own separator is the line.
              .headingRule(!showsCompleted)
            }
          }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .animation(Motion.spring, value: notes.tasks)
        .animation(Motion.spring, value: holds)
        .animation(Motion.spring, value: notes.taskDraft == nil)
        .animation(Motion.spring, value: sorting)
        .animation(Motion.spring, value: reversed)
        .animation(Motion.spring, value: showsCompleted)
        // The list holds the keyboard itself. With a task chosen, its fill shows where the person is; with none, the
        // system ring round the list does.
        .focusable()
        .focused($field, equals: .list)
        .focusEffectDisabled(notes.taskSelection != nil)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
          step(press.key == .upArrow ? -1 : 1, in: shown, scroll: scroll)
        }
        // A held key acts once: a repeating task must not move on twice.
        .onKeyPress(keys: [.return, .space, .escape, .delete, .deleteForward, "d", "r"], phases: .down) { press in key(press, in: shown, of: all) }
        // Edit > Delete. The key itself is taken above, once per press, and does the same.
        .onDeleteCommand(perform: chosen(in: shown).map { item in { remove(item, of: all) } })
        // Coming to Tasks brings the chosen row into view.
        .onChange(of: onScreen, initial: true) { reveal(scroll) }
        // Another view starts at its top, or at the chosen task where it has it. The first row scrolled to the bottom
        // stops at the top, so its heading stays above it.
        .onChange(of: notes.taskView) {
          if let chosen = shown.first(where: { $0.id == notes.taskSelection }) {
            scroll.scrollTo(chosen.id)
          } else if let first = shown.first {
            scroll.scrollTo(first.id, anchor: .bottom)
          }
        }
        .onChange(of: notes.draftFocus) {
          scroll.scrollTo(Self.draftRow)
          field = .draft
        }
      }
      .overlay {
        if open.isEmpty, notes.taskDraft == nil { empty }
      }
      .refading(notes.taskView)
    }
    .onChange(of: field) { old, new in
      if case .rename(let id) = old, new != old { Task { await notes.commitRename(id) } }
      // Tab moves between the text and the chips: only leaving them all is leaving the row. Looked at a turn later,
      // so a move from one to another is not read as leaving. A panel holding the keyboard is not either.
      if old?.inDraft == true, new?.inDraft != true {
        // Only the row that was left: after Return the next one may already be here.
        let left = notes.taskDraft?.id
        Task { if notes.taskDraft?.id == left, field?.inDraft != true, panel == nil { addDraft(again: false) } }
      }
    }
    .onChange(of: panel) { _, open in if open == nil, onScreen, notes.taskDraft != nil { field = .draft } }
    .onChange(of: notes.taskView) { letGo() }
    .onChange(of: notes.query) { letGo() }
    .onChange(of: pastReminders) { letGo() }
    .onChange(of: onScreen, initial: true) { follow() }
    .onDisappear { leave() }
    #if SELF_TEST
      .onReceive(NotificationCenter.default.publisher(for: Measure.openDraftPanel)) { _ in panel = Panel(row: Self.draftRow, focus: .due) }
    #endif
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

  private func reveal(_ scroll: ScrollViewProxy) {
    if onScreen, let chosen = notes.taskSelection { scroll.scrollTo(chosen) }
  }

  private func follow() {
    guard !onScreen else { return clicks.watch { dismiss() } }
    leave()
    // With its date panel open the row does not hold the keyboard, so losing it would add nothing. Adding twice is
    // refused by the model.
    addDraft(again: false)
  }

  /// Another page takes this one's place: nothing opened from the list stays up, and it gives up the keyboard.
  private func leave() {
    letGo()
    clicks.stop()
    panel = nil
    removal = nil
    field = nil
  }

  /// A click on empty space, or Escape: nothing stays chosen, and a typed new task is added.
  private func dismiss() {
    notes.openedTask = nil
    if field != nil { field = .list }
  }

  /// The heading every list shares.
  private func heading(_ group: TaskGroup, count: Int) -> ListHeadingLabel {
    ListHeadingLabel(words: HeadingCount(title: group.rawValue, count: count), unit: ("task", "tasks"), overdue: group == .overdue)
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

  /// A title or the new task being typed keeps its own keys, and so does an open date panel.
  private var keysAreTheLists: Bool { panel == nil && (field == nil || field == .list) }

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

  /// The task the list's keys and Edit > Delete act on.
  private func chosen(in shown: [NoteTask]) -> NoteTask? {
    keysAreTheLists ? shown.first { $0.id == notes.taskSelection } : nil
  }

  private func key(_ press: KeyPress, in shown: [NoteTask], of all: [NoteTask]) -> KeyPress.Result {
    guard let item = chosen(in: shown) else { return .ignored }
    switch press.key {
    case .escape: dismiss()
    case .delete, .deleteForward:
      guard press.modifiers.isEmpty else { return .ignored }
      remove(item, of: all)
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

  private func line(_ item: NoteTask, among inNote: [String: [NoteTask]], today: Day) -> some View {
    let key = RowKey(
      item: item, siblings: inNote[item.noteID] ?? [], chosen: notes.taskSelection == item.id,
      overdue: TaskGroup(item.task, now: Date(), calendar: Day.choiceCalendar()) == .overdue, asked: panel?.row == item.id,
      today: today)
    return EquatableRow(key: key) { row(key) }.equatable()
  }

  private func row(_ key: RowKey) -> some View {
    let item = key.item, all = key.siblings, chosen = key.chosen, overdue = key.overdue
    let name = item.task.title, schedulable = canSchedule(item)
    return HStack(alignment: .firstTextBaseline) {
      if item.canCheck() {
        Button { check(item) } label: { box(done: item.task.done) }
          .buttonStyle(.borderless)
          .accessibilityLabel(item.task.done ? "Uncheck \(name)" : "Check \(name)")
      } else if item.task.done {
        Image(systemName: "checkmark").accessibilityLabel("Completed")
      }
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        title(item)
        TaskChips(
          schedule: item.task.schedule, enabled: schedulable, overdue: overdue, set: { set(item, $0) },
          custom: { schedule(item, $0) }, noteName: item.title,
          more: { actions(item, of: all) }
        ) {
          Text(item.title)
            .font(.caption)
            .foregroundStyle(.secondary)
            .onTapGesture { open(item) }
            .help("Open \(item.location)")
            .accessibilityAddTraits(.isLink)
            .accessibilityAction { open(item) }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .contentShape(Rectangle())
    .onTapGesture { choose(item) }
    // The list's own ring is off while a task is chosen; the controls in a row keep theirs.
    .focusEffectDisabled(false)
    .popover(isPresented: presented(item.id), arrowEdge: .trailing) {
      if let asked = panel, let first = asked.item {
        ScheduleSheet.editing(first, notes: notes, focus: asked.focus) { panel = nil }
      }
    }
    .contextMenu { Deferred { TaskMenuContent(items: actions(item, of: all)) } }
    .swipeActions(edge: .leading) {
      if item.canCheck() {
        Button { check(item) } label: {
          Label(item.task.done ? "Not Done" : "Done", systemImage: item.task.done ? Metric.taskCheck.open : "checkmark")
        }
        .tint(.green)
      }
    }
    .swipeActions(edge: .trailing) {
      Button { remove(item, of: all) } label: { Label("Delete", systemImage: "trash") }.tint(.red)
      if schedulable {
        Button { schedule(item, .due) } label: { Label("Date", systemImage: "calendar") }.tint(.orange)
      }
    }
    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    .listRowBackground(chosen ? RoundedRectangle(cornerRadius: Metric.corner).fill(.quaternary).padding(.horizontal, Metric.gap) : nil)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(overdue ? "Overdue, \(name)" : name)
    .accessibilityAddTraits(chosen ? .isSelected : [])
    .accessibilityAction { choose(item) }
    // Plain buttons only. With the date menus in here, VoiceOver's press ran "Date…" instead of choosing the row.
    .accessibilityActions { Deferred { TaskMenuContent(items: edits(item) + [deletion(item, of: all)]) } }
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

  /// The editor's round check: a quiet ring, and an accent ring with a dot once done.
  private func box(done: Bool) -> some View {
    Image(systemName: done ? Metric.taskCheck.done : Metric.taskCheck.open)
      .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
      .contentTransition(.symbolEffect(.replace))
  }

  @ViewBuilder private func title(_ item: NoteTask) -> some View {
    if notes.taskRenames[item.id]?.item.task.line == item.task.line {
      TextField("Task title", text: typed(item.id))
        .textFieldStyle(.plain)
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
        .lineLimit(1)
        .help(canRename(item) ? "\(item.task.title)\nDouble-click to rename" : "\(item.task.title)\nDouble-click to open in the note")
        // Alongside the list's own click, so selecting never waits for a second one.
        .simultaneousGesture(TapGesture().onEnded { choose(item) })
        .simultaneousGesture(TapGesture(count: 2).onEnded { rename(item) })
    }
  }

  private func actions(_ item: NoteTask, of all: [NoteTask]) -> [TaskMenuItem] {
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

  private var draftText: Binding<String> {
    Binding(get: { notes.taskDraft?.text ?? "" }, set: { notes.taskDraft?.text = $0 })
  }

  private func draftRow(calendar: Calendar) -> some View {
    let draft = notes.taskDraft
    let note = targets.first { $0.id == draft?.target }?.name ?? NewTask.noteTitle
    let schedule = draft?.schedule ?? Schedule()
    let set: (Schedule) -> Void = { notes.taskDraft?.schedule = $0 }
    let custom: (ScheduleSheet.Focus) -> Void = { panel = Panel(row: Self.draftRow, focus: $0) }
    return HStack(alignment: .firstTextBaseline) {
      box(done: false).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        TextField("New task", text: draftText)
          .textFieldStyle(.plain)
          .focused($field, equals: .draft)
          .disabled(notes.draftAdding)
          .onSubmit { addDraft(again: true) }
        TaskChips(
          schedule: schedule, enabled: !notes.draftAdding, overdue: false, set: set, custom: custom, focus: $field,
          noteName: "Save in: \(note)",
          more: { TaskOptions(schedule: schedule, set: set, custom: custom).all + [.submenu("Save in: \(note)") { places }] }
        ) {
          Menu("Save in: \(note)") { TaskMenuContent(items: places) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .font(.caption)
            .foregroundStyle(.secondary)
            .focused($field, equals: .chip(3))
            .disabled(notes.draftAdding)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .focusEffectDisabled(false)
    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    .onExitCommand { dismiss() }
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

  private var places: [TaskMenuItem] {
    ([(nil, NewTask.noteTitle)] + targets.map { (Optional($0.id), $0.name) }).map { id, name in
      .choice(name: name, current: notes.taskDraft?.target == id) { notes.taskDraft?.target = id }
    }
  }

  /// Writes the typed task. `again` starts the next row for the same note.
  private func addDraft(again: Bool) {
    guard let draft = notes.taskDraft else { return }
    let view = notes.taskView
    Task {
      guard let result = await notes.addDraft() else { return }
      if case .notAdded(let why) = result {
        notes.notice = Notice(kind: .error, title: "The task was not added", message: why)
        return
      }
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
    }
  }
}

/// What a task's row is drawn from. A row with the same values is not built again, so choosing one does not rebuild
/// the others. `siblings` are its note's tasks, which its Delete checks against.
private struct RowKey: Equatable, Sendable {
  let item: NoteTask
  let siblings: [NoteTask]
  let chosen, overdue: Bool
  /// Its date panel is open.
  let asked: Bool
  /// Dates are worded from today.
  let today: Day
}

private struct EquatableRow<Content: View>: View, Equatable {
  nonisolated let key: RowKey
  @ViewBuilder let content: () -> Content
  var body: some View { content() }
  nonisolated static func == (one: Self, other: Self) -> Bool { one.key == other.key }
}

/// A click on the empty space of a list, below or beside its rows. The click goes on to where it was going.
@MainActor private final class EmptyClick {
  private var monitor: Any?

  func watch(_ run: @escaping () -> Void) {
    guard monitor == nil else { return }
    monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
      MainActor.assumeIsolated {
        guard let hit = event.window?.contentView?.hitTest(event.locationInWindow) else { return }
        let view = (hit as? NSClipView)?.documentView ?? (hit as? NSScrollView)?.documentView ?? hit
        guard let table = view as? NSTableView, table.row(at: table.convert(event.locationInWindow, from: nil)) < 0 else { return }
        run()
      }
      return event
    }
  }

  func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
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

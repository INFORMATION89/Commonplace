import SwiftUI

/// What can hold the keyboard in the new task's row.
enum TaskField: Hashable {
  case draft, chip(Int)
}

/// The new task being typed, in the table's own row for it. The one SwiftUI row: there is never more than one.
struct TaskDraftRow: View {
  @Bindable var notes: NotesModel
  /// Escape: the keyboard goes back to the list.
  let leave: () -> Void
  let onScreen: Bool

  @FocusState private var field: TaskField?
  /// The date panel, when it is open.
  @State private var panel: ScheduleSheet.Focus?
  /// The notes a new task can go into.
  @State private var targets: [(id: String, name: String)] = []

  var body: some View {
    let draft = notes.taskDraft
    let note = targets.first { $0.id == draft?.target }?.name ?? NewTask.noteTitle
    let schedule = draft?.schedule ?? Schedule()
    let set: (Schedule) -> Void = { notes.taskDraft?.schedule = $0 }
    let custom: (ScheduleSheet.Focus) -> Void = { panel = $0 }
    HStack(alignment: .firstTextBaseline, spacing: Metric.gap) {
      Image(systemName: Metric.taskCheck.open).foregroundStyle(.secondary).frame(width: Metric.taskSymbol).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        TextField("New task", text: Binding(get: { notes.taskDraft?.text ?? "" }, set: { notes.taskDraft?.text = $0 }))
          .textFieldStyle(.plain)
          .focused($field, equals: .draft)
          .disabled(notes.draftAdding)
          .onSubmit { add(again: true) }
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
    .frame(maxHeight: .infinity)
    .onExitCommand(perform: leave)
    .popover(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } }), arrowEdge: .trailing) {
      if let focus = panel, let schedule = notes.taskDraft?.schedule {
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
    .onChange(of: notes.draftFocus) { field = .draft }
    // Tab moves between the text and the chips: only leaving them all is leaving the row. Looked at a turn later,
    // so a move from one to another is not read as leaving. A panel holding the keyboard is not either.
    .onChange(of: field) { old, new in
      guard old != nil, new == nil else { return }
      // Only the row that was left: after Return the next one may already be here.
      let left = notes.taskDraft?.id
      Task { if notes.taskDraft?.id == left, field == nil, panel == nil { add(again: false) } }
    }
    .onChange(of: panel) { _, open in if open == nil, onScreen, notes.taskDraft != nil { field = .draft } }
    // Another page takes this one's place: the panel goes and the row gives up the keyboard.
    .onChange(of: onScreen) { _, shown in
      if !shown {
        panel = nil
        field = nil
      }
    }
    #if SELF_TEST
      .onReceive(NotificationCenter.default.publisher(for: Measure.openDraftPanel)) { _ in panel = .due }
    #endif
  }

  private var places: [TaskMenuItem] {
    ([(nil, NewTask.noteTitle)] + targets.map { (Optional($0.id), $0.name) }).map { id, name in
      .choice(name: name, current: notes.taskDraft?.target == id) { notes.taskDraft?.target = id }
    }
  }

  private func add(again: Bool) { Self.add(notes, again: again) }

  /// Writes the typed task. `again` starts the next row for the same note.
  static func add(_ notes: NotesModel, again: Bool) {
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

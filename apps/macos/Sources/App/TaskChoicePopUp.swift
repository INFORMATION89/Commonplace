import AppKit

/// The Tasks list's choices for a chip clicked in a note: the same items, date panel and Only This One / All Future
/// question. The new line is saved as a change from the list is, through the open note's page, with Undo.
@MainActor enum TaskChoicePopUp {
  static let unavailableNotice = Notice(
    kind: .error, title: "That task’s dates can’t be changed here",
    message: "Change them in the note’s text, or uncheck the task first.")

  /// `item` is the clicked line (`NotesModel.openTaskLine`) and `rect` the chip, in `view`'s coordinates.
  /// The keyboard goes back to `view`, where the chip stays selected.
  static func show(_ item: NoteTask, field: TaskChoiceField, beside rect: NSRect, of view: NSView, notes: NotesModel) {
    menu(item, field: field, beside: rect, of: view, notes: notes)
      .popUp(positioning: nil, at: NSPoint(x: rect.minX, y: view.isFlipped ? rect.maxY : rect.minY), in: view)
    view.window?.makeFirstResponder(view)
  }

  /// The three as submenus, for the right-click menu of a task line in a note.
  static func items(_ item: NoteTask, beside rect: NSRect, of view: NSView, notes: NotesModel) -> [NSMenuItem] {
    let fields: [(String, TaskChoiceField)] = [("Due Date", .due), ("Reminder", .reminder), ("Repeat", .repeats)]
    return fields.map { title, field in
      let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      parent.submenu = menu(item, field: field, beside: rect, of: view, notes: notes)
      return parent
    }
  }

  private static func menu(
    _ item: NoteTask, field: TaskChoiceField, beside rect: NSRect, of view: NSView, notes: NotesModel
  ) -> NSMenu {
    let options = TaskOptions(
      schedule: item.task.schedule,
      set: { ScheduleSheet.write($0, of: item, choice: ReminderCenter.shared.choice(for: item), notes: notes) },
      custom: { [weak view] in ScheduleSheet.present(item, notes: notes, focus: $0, beside: rect, of: view) })
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in options.items(field) {
      switch entry {
      case .divider: menu.addItem(.separator())
      case let .choice(name, current, enabled, run):
        let row = Action(name, run)
        row.state = current ? .on : .off
        row.isEnabled = enabled
        menu.addItem(row)
      }
    }
    return menu
  }

  private final class Action: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, _ run: @escaping () -> Void) {
      self.run = run
      super.init(title: title, action: #selector(fire), keyEquivalent: "")
      target = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not used") }
    @objc private func fire() { run() }
  }
}

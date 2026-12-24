import AppKit

/// The Tasks list's choices for a chip clicked in a note: the same items, date panel and Only This One / All Future
/// question. The new line is saved as a change from the list is, through the open note's page, with Undo.
@MainActor enum TaskChoicePopUp {
  /// `item` is the clicked line (`NotesModel.openTaskLine`) and `rect` the chip, in `view`'s coordinates.
  static func show(_ item: NoteTask, field: TaskChoiceField, beside rect: NSRect, of view: NSView, notes: NotesModel) {
    let options = TaskOptions(
      schedule: item.task.schedule,
      set: { ScheduleSheet.write($0, of: item, choice: ReminderCenter.shared.choice(for: item), notes: notes) },
      custom: { ScheduleSheet.present(item, notes: notes, focus: $0, beside: rect, of: view) })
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
    menu.popUp(positioning: nil, at: NSPoint(x: rect.minX, y: view.isFlipped ? rect.maxY : rect.minY), in: view)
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

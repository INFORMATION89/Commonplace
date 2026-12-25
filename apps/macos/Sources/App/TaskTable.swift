import AppKit
import SwiftUI

/// What the Tasks table can do; the list does it.
struct TaskTableActions {
  var choose: (NoteTask) -> Void
  var dismiss: () -> Void
  var open: (NoteTask) -> Void
  var rename: (NoteTask) -> Void
  var check: (NoteTask) -> Void
  var schedule: (NoteTask, ScheduleSheet.Focus) -> Void
  var set: (NoteTask, Schedule) -> Void
  var remove: (NoteTask, [NoteTask]) -> Void
  var canRename: (NoteTask) -> Bool
  /// The "…" and right-click menu of a row, and what VoiceOver's list of actions offers.
  var menu: (TaskListLine.Row) -> [TaskMenuItem]
  var voiceOver: (TaskListLine.Row) -> [TaskMenuItem]
  var typed: (UUID, String) -> Void
  /// Writes a title; false where it was refused and is still being renamed.
  var commit: (UUID) async -> Bool
  var cancelRename: (UUID) -> Void
  var newTask: () -> Void
  var toggleCompleted: () -> Void
}

/// The date panel asked for, by the task it was opened for.
struct TaskPanel: Equatable {
  var item: NoteTask
  var focus: ScheduleSheet.Focus
}

/// A title to take the keyboard, asked for once.
struct TaskEditing: Equatable {
  var id: String
  var serial: Int
}

/// The Tasks list as a table with AppKit cells, so a change of list does not build a view tree for every row. Only the
/// new task's row is SwiftUI.
struct TaskTable: NSViewRepresentable {
  let lines: [TaskListLine]
  let chosen: String?
  /// The titles being renamed, by row.
  let renames: [String: TaskRename]
  let editing: TaskEditing?
  let panel: TaskPanel?
  /// A change of this is another list: it is shown at once, from the top or at the chosen task.
  let key: String
  let draftFocus: Int
  /// False while another page covers the list, which stays built.
  let onScreen: Bool
  /// True from macOS 26, as for the note list.
  let reachesTop: Bool
  let actions: TaskTableActions
  /// Built with the way back to the list, for the keyboard.
  let draft: (_ focusList: @escaping () -> Void) -> AnyView
  /// The date panel's content, and word that it closed.
  let panelContent: (TaskPanel) -> AnyView
  let panelClosed: () -> Void

  func makeCoordinator() -> TaskTableCoordinator { TaskTableCoordinator() }

  func makeNSView(context: Context) -> NSScrollView {
    let table = TaskTableView()
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("task"))
    column.resizingMask = .autoresizingMask
    table.addTableColumn(column)
    table.headerView = nil
    table.style = .inset
    table.selectionHighlightStyle = .regular
    table.gridStyleMask = .solidHorizontalGridLineMask
    table.gridColor = .separatorColor
    table.allowsEmptySelection = true
    table.allowsMultipleSelection = false
    table.allowsTypeSelect = false
    table.floatsGroupRows = true
    table.intercellSpacing = .zero
    table.backgroundColor = .clear
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    table.setAccessibilityIdentifier("taskList")
    table.setAccessibilityLabel("Tasks")
    let coordinator = context.coordinator
    coordinator.table = table
    table.coordinator = coordinator
    table.dataSource = coordinator
    table.delegate = coordinator
    let menu = NSMenu()
    menu.delegate = coordinator
    menu.autoenablesItems = false
    table.menu = menu
    table.target = coordinator
    table.action = #selector(TaskTableCoordinator.clicked)
    table.doubleAction = #selector(TaskTableCoordinator.doubleClicked)
    coordinator.watchClicks()
    coordinator.watchWording()
    let scroll = ListScrollView()
    scroll.documentView = table
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.automaticallyAdjustsContentInsets = reachesTop
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    // Truly hidden, so its rows are out of the key loop and give up the keyboard. A title being typed is written.
    if !onScreen, !scroll.isHidden {
      if let responder = scroll.window?.firstResponder as? NSView, responder.isDescendant(of: scroll) {
        scroll.window?.makeFirstResponder(nil)
      }
      context.coordinator.closePanel()
    }
    let arrives = onScreen && scroll.isHidden
    scroll.isHidden = !onScreen
    context.coordinator.update(self, arrives: arrives)
  }

  static func dismantleNSView(_ scroll: NSScrollView, coordinator: TaskTableCoordinator) {
    coordinator.stop()
  }
}

@MainActor final class TaskTableCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate, NSPopoverDelegate {
  weak var table: TaskTableView?
  private var view: TaskTable?
  private(set) var lines: [TaskListLine] = []
  /// True while the table is brought to the model's choice: that is not the person choosing.
  private var syncing = false
  private var popover: NSPopover?
  private var asked: TaskPanel?
  private var clickAway: Any?
  private var rewording: [NSObjectProtocol] = []
  /// The new task's row, built once and kept while it scrolls or other rows change.
  private let draft = NSHostingView(rootView: AnyView(EmptyView()))

  func update(_ new: TaskTable, arrives: Bool) {
    guard let table else { return }
    let old = view
    view = new
    let before = lines
    lines = new.lines
    draft.rootView = new.draft { [weak table] in
      table?.window?.makeFirstResponder(table)
    }
    syncing = true
    let another = old?.key != new.key
    if another { closePanel() }
    let moved = releaseMovedTitle(new.renames)
    // Another list is filled afresh. Not while a task is being typed: taking its row out of the table would take the
    // keyboard from it, and so add it.
    if old == nil || (another && !(before.contains(.draft) && lines.contains(.draft))) {
      table.reloadData()
    } else {
      apply(from: before, still: another || Motion.still)
    }
    if another, index(of: new.chosen) == nil { (table.enclosingScrollView as? ListScrollView)?.show(place: 0) }
    select(new.chosen)
    syncing = false
    if let moved { follow(moved, another: another) }
    // Another list starts at its top, or at the chosen task where it has it; so does coming to Tasks.
    if arrives || old?.key != new.key || old?.chosen != new.chosen, let row = index(of: new.chosen) { table.scrollRowToVisible(row) }
    if old != nil, old?.draftFocus != new.draftFocus, let row = lines.firstIndex(of: .draft) { table.scrollRowToVisible(row) }
    if let editing = new.editing, editing != old?.editing { focusTitle(editing.id) }
    showPanel(new.panel)
  }

  private func index(of id: String?) -> Int? {
    guard let id else { return nil }
    return lines.firstIndex { $0.row?.item.id == id }
  }

  private func apply(from before: [TaskListLine], still: Bool) {
    guard let table else { return }
    let change = ListChange(from: before.map(\.id), to: lines.map(\.id))
    if !change.isEmpty {
      NSAnimationContext.beginGrouping()
      if still { NSAnimationContext.current.duration = 0 }
      table.beginUpdates()
      for step in change.steps {
        switch step {
        case .remove(let row): table.removeRows(at: [row], withAnimation: still ? [] : .effectFade)
        case .move(let from, let to): table.moveRow(at: from, to: to)
        case .insert(let row): table.insertRows(at: [row], withAnimation: still ? [] : .effectFade)
        }
      }
      table.endUpdates()
      NSAnimationContext.endGrouping()
    }
    refill()
  }

  /// Rows that stayed show what they hold now.
  private func refill() {
    guard let table else { return }
    table.enumerateAvailableRowViews { rowView, row in
      guard lines.indices.contains(row) else { return }
      style(rowView, at: row)
      if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) { fill(cell, at: row) }
    }
  }

  private func select(_ id: String?) {
    guard let table else { return }
    if let row = index(of: id) {
      if table.selectedRow != row { table.selectRowIndexes([row], byExtendingSelection: false) }
    } else if table.selectedRow >= 0 {
      table.deselectAll(nil)
    }
    // With a task chosen, its fill shows where the person is; with none, the system ring does.
    table.focusRingType = index(of: id) == nil ? .default : .none
  }

  // MARK: Rows

  func numberOfRows(in tableView: NSTableView) -> Int { lines.count }

  func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool { lines.indices.contains(row) && lines[row].isHeading }

  func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { lines.indices.contains(row) && lines[row].row != nil }

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    guard lines.indices.contains(row) else { return TaskCell.height }
    return switch lines[row] {
    case .lead: Metric.listLead
    case .heading: ListHeading.height
    case .task, .draft: TaskCell.height
    case .newTask: Metric.listRow.heading + Metric.listRow.padding
    }
  }

  func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
    let view = tableView.makeView(withIdentifier: TaskRowView.reuse, owner: nil) as? TaskRowView ?? TaskRowView()
    view.identifier = TaskRowView.reuse
    style(view, at: row)
    return view
  }

  private func style(_ view: NSTableRowView, at row: Int) {
    guard let view = view as? NoteRowView, lines.indices.contains(row) else { return }
    view.isHeading = lines[row].isHeading
    // Nothing is drawn under the room at the top or under the button that starts a task.
    view.isLead = lines[row] == .lead || lines[row] == .newTask
    view.setAccessibilityElement(lines[row] != .lead)
    view.beforeHeading = lines.indices.contains(row + 1) && lines[row + 1].isHeading
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    guard lines.indices.contains(row) else { return nil }
    let cell: NSView?
    switch lines[row] {
    case .lead: return nil
    case .draft: return draft
    case .heading:
      cell = tableView.makeView(withIdentifier: NoteHeadingCell.reuse, owner: nil) ?? NoteHeadingCell()
    case .task:
      cell = tableView.makeView(withIdentifier: TaskCell.reuse, owner: nil) ?? TaskCell()
    case .newTask:
      cell = tableView.makeView(withIdentifier: NewTaskCell.reuse, owner: nil) ?? NewTaskCell()
    }
    if let cell { fill(cell, at: row) }
    return cell
  }

  private func fill(_ cell: NSView, at row: Int) {
    guard let view else { return }
    switch (lines[row], cell) {
    case let (.heading(group, count, expanded), cell as NoteHeadingCell):
      cell.show(
        HeadingCount(title: group.rawValue, count: count), book: nil, unit: ("task", "tasks"), overdue: group == .overdue,
        expanded: expanded, toggle: view.actions.toggleCompleted)
    case let (.task(line), cell as TaskCell):
      cell.show(line, rename: view.renames[line.item.id], actions: view.actions)
    case let (.newTask, cell as NewTaskCell):
      cell.run = view.actions.newTask
    default: break
    }
  }

  private func cell(at row: Int) -> TaskCell? {
    table?.view(atColumn: 0, row: row, makeIfNecessary: false) as? TaskCell
  }

  private func focusTitle(_ id: String, selecting: NSRange? = nil) {
    guard let table, let row = index(of: id) else { return }
    table.scrollRowToVisible(row)
    (table.view(atColumn: 0, row: row, makeIfNecessary: true) as? TaskCell)?.editTitle(selecting: selecting)
  }

  /// An open title whose rename is no longer under its row is closed, unwritten, before the rows change.
  private func releaseMovedTitle(_ renames: [String: TaskRename]) -> (key: UUID, selection: NSRange)? {
    guard let table, let editor = table.window?.firstResponder as? NSText, editor.isDescendant(of: table) else { return nil }
    var view = editor.superview
    while let each = view, !(each is TaskCell) { view = each.superview }
    guard let cell = view as? TaskCell, let id = cell.rowID, let key = cell.rename?.key, renames[id]?.key != key else { return nil }
    let selection = editor.selectedRange
    cell.releaseTitle()
    return (key, selection)
  }

  /// The keyboard goes back into the title in its new row. Where the list has no such row, the words are written if the
  /// task still is, and nothing stays chosen: the next letters typed are not commands for another task.
  private func follow(_ moved: (key: UUID, selection: NSRange), another: Bool) {
    guard let view else { return }
    if let id = view.renames.row(of: moved.key) { return focusTitle(id, selecting: moved.selection) }
    let actions = view.actions
    Task { @MainActor in
      _ = await actions.commit(moved.key)
      if !another { actions.dismiss() }
    }
  }

  // MARK: Choosing

  private func line(at row: Int) -> TaskListLine.Row? { lines.indices.contains(row) ? lines[row].row : nil }

  @objc func clicked() {
    guard let table, let line = line(at: table.clickedRow) else { return }
    view?.actions.choose(line.item)
  }

  @objc func doubleClicked() {
    guard let table, let event = NSApp.currentEvent, let line = line(at: table.clickedRow), let cell = cell(at: table.clickedRow),
      cell.titleContains(cell.convert(event.locationInWindow, from: nil))
    else { return }
    view?.actions.rename(line.item)
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard !syncing, let table, let line = line(at: table.selectedRow) else { return }
    view?.actions.choose(line.item)
  }

  // MARK: Keys

  private var chosen: TaskListLine.Row? { line(at: index(of: view?.chosen) ?? -1) }

  /// False where the key is not one of the list's.
  func key(_ event: NSEvent) -> Bool {
    guard let view else { return false }
    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
    let code = event.keyCode
    if code == 125 || code == 126 {
      let ids = lines.compactMap(\.row).map(\.item.id)
      guard let id = TaskStep.next(from: view.chosen, by: code == 126 ? -1 : 1, in: ids), let row = index(of: id), let line = line(at: row)
      else { return false }
      view.actions.choose(line.item)
      table?.scrollRowToVisible(row)
      return true
    }
    guard let line = chosen else { return false }
    let item = line.item
    let run: () -> Void
    switch (code, event.charactersIgnoringModifiers) {
    case (53, _): run = view.actions.dismiss
    case (51, _), (117, _):
      guard modifiers.isEmpty else { return false }
      run = { view.actions.remove(item, line.siblings) }
    case (36, _), (76, _): run = { modifiers.contains(.command) ? view.actions.open(item) : view.actions.rename(item) }
    case (49, _): run = { view.actions.check(item) }
    case (_, "d") where modifiers.isEmpty: run = { view.actions.schedule(item, .due) }
    case (_, "r") where modifiers.isEmpty: run = { view.actions.schedule(item, .reminder) }
    default: return false
    }
    // A held key acts once: a repeating task must not move on twice.
    if !event.isARepeat { run() }
    return true
  }

  /// Edit > Delete also reaches the table from a button focused in any row, which is not the chosen task.
  var canDelete: Bool { table?.hasKeyboard == true && chosen != nil }

  func deleteChosen() {
    if canDelete, let line = chosen { view?.actions.remove(line.item, line.siblings) }
  }

  func dismiss() { view?.actions.dismiss() }

  // MARK: Row actions (the system's swipe)

  func tableView(_ tableView: NSTableView, rowActionsForRow row: Int, edge: NSTableView.RowActionEdge) -> [NSTableViewRowAction] {
    guard let line = line(at: row), let actions = view?.actions else { return [] }
    let item = line.item
    func button(_ title: String, _ symbol: String, _ color: NSColor, _ run: @escaping () -> Void) -> NSTableViewRowAction {
      let style: NSTableViewRowAction.Style = color == .systemRed ? .destructive : .regular
      let button = NSTableViewRowAction(style: style, title: title) { [weak tableView] _, _ in
        tableView?.rowActionsVisible = false
        run()
      }
      button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
      button.backgroundColor = color
      return button
    }
    if edge == .leading {
      guard item.canCheck() else { return [] }
      let done = item.task.done
      return [button(done ? "Not Done" : "Done", done ? Metric.taskCheck.open : "checkmark", .systemGreen) { actions.check(item) }]
    }
    var buttons = [button("Delete", "trash", .systemRed) { actions.remove(item, line.siblings) }]
    if !item.task.done && item.task.canSchedule {
      buttons.append(button("Date", "calendar", .systemOrange) { actions.schedule(item, .due) })
    }
    return buttons
  }

  /// Another language, clock, time zone or day changes what a row says though its task did not change.
  func watchWording() {
    guard rewording.isEmpty else { return }
    let names = [NSLocale.currentLocaleDidChangeNotification, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged]
    rewording = names.map { name in
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          TaskCell.wording += 1
          self?.refill()
        }
      }
    }
  }

  /// A click anywhere outside the list puts an open row back (the system only does so for clicks inside it).
  func watchClicks() {
    guard clickAway == nil else { return }
    clickAway = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
      MainActor.assumeIsolated {
        guard let table = self?.table, table.rowActionsVisible, event.window === table.window else { return }
        if !table.bounds.contains(table.convert(event.locationInWindow, from: nil)) { table.rowActionsVisible = false }
      }
      return event
    }
  }

  func stop() {
    closePanel()
    for observer in rewording { NotificationCenter.default.removeObserver(observer) }
    rewording = []
    if let clickAway { NSEvent.removeMonitor(clickAway) }
    clickAway = nil
  }

  // MARK: Right-click

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    guard let table, let line = line(at: table.clickedRow), let actions = view?.actions else { return }
    let built = TaskMenu.menu(actions.menu(line))
    for item in built.items {
      built.removeItem(item)
      menu.addItem(item)
    }
  }

  // MARK: The date panel

  private func showPanel(_ panel: TaskPanel?) {
    guard panel != asked else { return }
    closePanel()
    guard let panel, let table, let view, let row = index(of: panel.item.id) else {
      // Its row is gone, so there is nowhere to show it.
      if panel != nil { let closed = view?.panelClosed; Task { closed?() } }
      return
    }
    asked = panel
    table.scrollRowToVisible(row)
    let popover = NSPopover()
    popover.behavior = .transient
    popover.animates = !Motion.still
    popover.delegate = self
    let host = NSHostingController(rootView: view.panelContent(panel))
    host.sizingOptions = .preferredContentSize
    popover.contentViewController = host
    self.popover = popover
    popover.show(relativeTo: table.rect(ofRow: row), of: table, preferredEdge: .maxX)
  }

  /// Closed by the list: the delegate says nothing back.
  func closePanel() {
    popover?.delegate = nil
    popover?.close()
    popover = nil
    asked = nil
  }

  /// Closed by the person, with a click elsewhere or Escape.
  func popoverDidClose(_ notification: Notification) {
    popover = nil
    asked = nil
    view?.panelClosed()
  }
}

/// The table's keys, a click on its empty space and Edit > Delete.
final class TaskTableView: NSTableView, NSMenuItemValidation {
  weak var coordinator: TaskTableCoordinator?

  var hasKeyboard: Bool { window?.firstResponder === self }

  /// The list's keys are for the list alone: one passed up from a button in a row must not act on the chosen task.
  override func keyDown(with event: NSEvent) {
    if !hasKeyboard || coordinator?.key(event) != true { super.keyDown(with: event) }
  }

  override func mouseDown(with event: NSEvent) {
    let empty = row(at: convert(event.locationInWindow, from: nil)) < 0
    super.mouseDown(with: event)
    if empty {
      window?.makeFirstResponder(self)
      coordinator?.dismiss()
    }
  }

  @objc func delete(_ sender: Any?) { coordinator?.deleteChosen() }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    item.action != #selector(delete(_:)) || coordinator?.canDelete == true
  }
}

/// A task's row: the note list's line under it, and a quiet rounded fill when it is chosen.
private final class TaskRowView: NoteRowView {
  static let task = NSUserInterfaceItemIdentifier("taskRow")
  override class var reuse: NSUserInterfaceItemIdentifier { task }

  override func drawSelection(in dirtyRect: NSRect) {
    NSColor.quaternarySystemFill.setFill()
    NSBezierPath(roundedRect: bounds.insetBy(dx: Metric.gap, dy: 0), xRadius: Metric.corner, yRadius: Metric.corner).fill()
  }

  override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
}

import AppKit
import CommonplaceCore
import SwiftUI

/// What the list's rows can do; the model does it.
struct NoteListActions {
  var open: (String) -> Void
  var rename: (String) -> Void
  var setPinned: (String, Bool) -> Void
  var delete: (String) -> Void
  /// The same two for a whole selection, as one batch.
  var setPinnedMany: ([String], Bool) -> Void
  var deleteMany: ([String]) -> Void
  var showInFinder: (NoteHit) -> Void
  var showInBinder: (NoteHit) -> Void
  var move: (NoteHit) -> Void
  var noteInfo: (NoteHit) -> Void
  var focusNote: () -> Void
}

/// The table, with what the self-test needs to see: how often it was reloaded whole, and the keys a list takes.
final class NoteTableView: NSTableView {
  /// Whole reloads so far. A pin, an unpin, a delete or a search changes rows one at a time and never reloads.
  private(set) var reloads = 0
  var onReturn: () -> Void = {}
  override func reloadData() {
    reloads += 1
    super.reloadData()
  }
  override func keyDown(with event: NSEvent) {
    // Return or Enter hands the keyboard to the note, as in Apple Notes.
    if [36, 76].contains(event.keyCode), event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
      onReturn()
      return
    }
    super.keyDown(with: event)
  }
}

/// The note list as the system's own table: native row actions (swipe) and animated changes. The list's state is the
/// model's; this only draws the lines it is given and animates from the lines it had to the lines it has.
struct NoteListView: NSViewRepresentable {
  let rows: [ListRow]
  let openID: String?
  let pinned: Set<String>
  /// The folders that are books, so a row's place shows which kind it is.
  let books: Set<String>
  /// The window's colour for the sticky section headings, so rows never show through them.
  let paper: NSColor?
  let actions: NoteListActions

  func makeCoordinator() -> NoteListCoordinator { NoteListCoordinator() }

  func makeNSView(context: Context) -> NSScrollView {
    let table = NoteTableView()
    let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
    column.resizingMask = .autoresizingMask
    table.addTableColumn(column)
    table.headerView = nil
    table.style = .inset
    table.selectionHighlightStyle = .regular
    // Thin separators between rows, inset from both edges (drawn by `NoteRowView`).
    table.gridStyleMask = .solidHorizontalGridLineMask
    table.gridColor = .separatorColor
    table.allowsEmptySelection = true
    table.allowsMultipleSelection = true
    table.floatsGroupRows = true
    table.intercellSpacing = .zero
    table.backgroundColor = .clear
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    // A note can be dragged into the sidebar, and only there: a private type, never out of the app.
    table.setDraggingSourceOperationMask(.move, forLocal: true)
    table.setDraggingSourceOperationMask([], forLocal: false)
    table.setAccessibilityIdentifier("noteList")
    table.setAccessibilityLabel("Notes")
    let coordinator = context.coordinator
    coordinator.table = table
    coordinator.watchClicks()
    table.dataSource = coordinator
    table.delegate = coordinator
    let menu = NSMenu()
    menu.delegate = coordinator
    table.menu = menu
    let scroll = NSScrollView()
    scroll.documentView = table
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.automaticallyAdjustsContentInsets = true
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    context.coordinator.update(self)
  }
}

@MainActor final class NoteListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
  weak var table: NoteTableView?
  private(set) var rows: [ListRow] = []
  var paper: NSColor?
  private var view: NoteListView?
  /// True while the app moves the selection to the open note: that is not the person choosing a row.
  private var syncing = false
  /// Whether the table has been filled once. Only that first fill reloads it whole.
  private var filled = false

  func update(_ new: NoteListView) {
    let keepSelection = view?.openID == new.openID && rows != new.rows && !selectedNoteIDs.isEmpty
    let booksChanged = filled && view?.books != new.books
    view = new
    paper = new.paper
    table?.onReturn = new.actions.focusNote
    apply(new.rows)
    if booksChanged { table?.reloadData(forRowIndexes: IndexSet(rows.indices), columnIndexes: [0]) }
    if !keepSelection || selectedNoteIDs.isEmpty { select(new.openID) }
  }

  /// Takes the table from the old lines to the new ones with row changes, never a whole reload (the first fill apart).
  private func apply(_ new: [ListRow]) {
    guard let table else { return }
    if !filled {
      filled = true
      rows = new
      table.reloadData()
      return
    }
    let old = rows
    // A selection of several notes follows them through the update: a pin moves rows, and rows come and go.
    let kept = selectedNoteIDs
    syncing = true
    defer { syncing = false }
    let change = ListChange(from: old.map(\.id), to: new.map(\.id))
    rows = new
    if !change.isEmpty {
      table.beginUpdates()
      // Steps that touch neighbouring rows go together, so a long list appearing or going is one change.
      var steps = change.steps[...]
      while let step = steps.popFirst() {
        switch step {
        case .remove(let first):
          var indexes = IndexSet(integer: first), last = first
          while case .remove(let next)? = steps.first, next == last - 1 { indexes.insert(next); last = next; steps.removeFirst() }
          // A fade alone: sliding rows at the same time as the ones beside them move reads as a jump.
          table.removeRows(at: indexes, withAnimation: .effectFade)
        case .move(let from, let to): table.moveRow(at: from, to: to)
        case .insert(let first):
          var indexes = IndexSet(integer: first), last = first
          while case .insert(let next)? = steps.first, next == last + 1 { indexes.insert(next); last = next; steps.removeFirst() }
          table.insertRows(at: indexes, withAnimation: .effectFade)
        }
      }
      table.endUpdates()
    }
    // What follows each visible line may have changed, and existing headings follow the current paper:
    // a row created before an appearance or palette change would otherwise keep the old heading colour.
    table.enumerateAvailableRowViews { view, index in
      guard let row = view as? NoteRowView else { return }
      row.beforeHeading = new.indices.contains(index + 1) && new[index + 1].hit == nil
      row.headingPaper = new.indices.contains(index) && new[index].hit == nil ? paper : nil
    }
    // A line that stayed but reads differently (a new title or preview) is redrawn alone.
    let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let changed = IndexSet(new.indices.filter { index in before[new[index].id].map { $0 != new[index] } ?? false })
    if !changed.isEmpty { table.reloadData(forRowIndexes: changed, columnIndexes: [0]) }
    if !kept.isEmpty {
      let restored = IndexSet(new.indices.filter { index in new[index].hit.map { kept.contains($0.meta.id) } ?? false })
      if !restored.isEmpty, restored != table.selectedRowIndexes {
        table.selectRowIndexes(restored, byExtendingSelection: false)
      }
    }
  }

  private func select(_ id: String?) {
    guard let table else { return }
    let wanted = id.flatMap { id in rows.firstIndex { $0.hit?.meta.id == id } }
    // A multi-selection that already holds the open note is the person's, not the app's to collapse.
    if let wanted, table.selectedRowIndexes.contains(wanted) { return }
    guard wanted != (table.selectedRow >= 0 ? table.selectedRow : nil) else { return }
    syncing = true
    defer { syncing = false }
    if let wanted {
      table.selectRowIndexes([wanted], byExtendingSelection: false)
      table.scrollRowToVisible(wanted)
    } else {
      table.deselectAll(nil)
    }
  }

  /// The notes selected, in row order.
  var selectedNoteIDs: [String] {
    table?.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].hit?.meta.id : nil } ?? []
  }

  // MARK: Data

  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

  func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
    rows.indices.contains(row) && rows[row].hit == nil
  }

  func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
    rows.indices.contains(row) && rows[row].hit != nil
  }

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    guard rows.indices.contains(row), let hit = rows[row].hit else { return Metric.listRow.heading }
    return NoteFolders(path: hit.meta.path).isEmpty ? Metric.listRow.note : Metric.listRow.noteWithFolders
  }

  func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
    let view = tableView.makeView(withIdentifier: NoteRowView.reuse, owner: nil) as? NoteRowView ?? NoteRowView()
    view.identifier = NoteRowView.reuse
    let isHeading = rows.indices.contains(row) && rows[row].hit == nil
    view.isHeading = isHeading
    view.headingPaper = isHeading ? paper : nil
    view.beforeHeading = rows.indices.contains(row + 1) && rows[row + 1].hit == nil
    return view
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    guard rows.indices.contains(row) else { return nil }
    switch rows[row] {
    case .heading(_, let title):
      let cell = tableView.makeView(withIdentifier: NoteHeadingCell.reuse, owner: nil) as? NoteHeadingCell ?? NoteHeadingCell()
      cell.show(title)
      return cell
    case .note(let hit):
      let cell = tableView.makeView(withIdentifier: NoteCell.reuse, owner: nil) as? NoteCell ?? NoteCell()
      cell.show(hit, books: view?.books ?? [])
      return cell
    }
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard !syncing, let table else { return }
    let ids = selectedNoteIDs
    guard !ids.isEmpty else { return }
    // The note already open stays while it is still part of the selection: a multi-selection does not switch notes.
    if let open = view?.openID, ids.contains(open) { return }
    // The row just clicked opens; for a keyboard selection, the last row reached.
    let target = table.clickedRow >= 0 && table.selectedRowIndexes.contains(table.clickedRow) ? table.clickedRow : table.selectedRowIndexes.last
    guard let target, rows.indices.contains(target), let id = rows[target].hit?.meta.id else { return }
    view?.actions.open(id)
  }

  // MARK: Dragging

  /// Rows drag as this drag's token under the app's own type, which only the sidebar's drop targets accept.
  /// The notes themselves are remembered here, not read back from the pasteboard.
  func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
    guard rows.indices.contains(row), rows[row].hit != nil else { return nil }
    let item = NSPasteboardItem()
    item.setString(NoteDragSession.shared.token, forType: NSPasteboard.PasteboardType(NoteDragSession.type))
    return item
  }

  func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession, willBeginAt screenPoint: NSPoint, forRowIndexes rowIndexes: IndexSet) {
    NoteDragSession.shared.begin(rowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].hit?.meta.id : nil })
  }

  func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    NoteDragSession.shared.end()
  }

  // MARK: Row actions (the system's swipe)

  /// The actions chosen in Settings for this side, the first being the one a full swipe runs.
  func tableView(_ tableView: NSTableView, rowActionsForRow row: Int, edge: NSTableView.RowActionEdge) -> [NSTableViewRowAction] {
    guard let hit = rows.indices.contains(row) ? rows[row].hit : nil, let view else { return [] }
    let key = edge == .leading ? AppConfig.swipeKeys.leading : AppConfig.swipeKeys.trailing
    let fallback = edge == .leading ? AppConfig.swipeDefaults.leading : AppConfig.swipeDefaults.trailing
    let chosen = SwipeActions.parse(UserDefaults.standard.string(forKey: key) ?? fallback)
    let id = hit.meta.id
    let isPinned = view.pinned.contains(id)
    return chosen.compactMap { action in
      let button: NSTableViewRowAction
      switch action {
      case .delete:
        button = NSTableViewRowAction(style: .destructive, title: "Delete") { _, _ in view.actions.delete(id) }
        button.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete")
        // The buttons' colours are set here, not left to the system: on some macOS releases the default draws no background.
        button.backgroundColor = .systemRed
      case .pin:
        // A note whose file has no id of its own yet cannot be pinned until it is first edited.
        guard isPinned || hit.meta.hasStableId else { return nil }
        button = NSTableViewRowAction(style: .regular, title: isPinned ? "Unpin" : "Pin") { [weak tableView] _, _ in
          tableView?.rowActionsVisible = false
          view.actions.setPinned(id, !isPinned)
        }
        button.image = NSImage(systemSymbolName: isPinned ? "pin.slash" : "pin", accessibilityDescription: button.title)
        button.backgroundColor = .systemOrange
      case .rename:
        button = NSTableViewRowAction(style: .regular, title: "Rename") { [weak tableView] _, _ in
          tableView?.rowActionsVisible = false
          view.actions.rename(id)
        }
        button.image = NSImage(systemSymbolName: "pencil", accessibilityDescription: "Rename")
        button.backgroundColor = .systemBlue
      case .finder:
        button = NSTableViewRowAction(style: .regular, title: "Show in Finder") { [weak tableView] _, _ in
          tableView?.rowActionsVisible = false
          view.actions.showInFinder(hit)
        }
        button.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Show in Finder")
        button.backgroundColor = .systemGray
      }
      return button
    }
  }

  // A click anywhere outside the list puts an open row back (the system only does so for clicks inside it).
  private var clickAway: Any?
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

  // MARK: Right-click

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    guard let table, let view, rows.indices.contains(table.clickedRow), let hit = rows[table.clickedRow].hit else { return }
    let actions = view.actions
    // The menu acts on the whole selection when the clicked row is part of it, as in Finder.
    let selected = selectedNoteIDs
    let ids = selected.contains(hit.meta.id) ? selected : [hit.meta.id]
    let hits = ids.compactMap { id in rows.compactMap(\.hit).first { $0.meta.id == id } }
    if ids.count == 1 {
      menu.addItem(ActionItem("Open") { actions.open(hit.meta.id) })
      menu.addItem(ActionItem("Rename") { actions.rename(hit.meta.id) })
      let place = NoteFolders(path: hit.meta.path)
      if !place.isEmpty {
        let title = view.books.contains(place.names.joined(separator: "/")) ? "Show in Book" : "Show in Binder"
        menu.addItem(ActionItem(title) { actions.showInBinder(hit) })
      }
      menu.addItem(ActionItem("Move To…") { actions.move(hit) })
      menu.addItem(ActionItem("Note Info") { actions.noteInfo(hit) })
    }
    let allPinned = ids.allSatisfy { view.pinned.contains($0) }
    let pin = ActionItem(allPinned ? "Unpin" : "Pin") { actions.setPinnedMany(ids, !allPinned) }
    pin.isEnabled = hits.count == ids.count && hits.allSatisfy { view.pinned.contains($0.meta.id) || $0.meta.hasStableId }
    menu.addItem(pin)
    if ids.count == 1 { menu.addItem(ActionItem("Show in Finder") { actions.showInFinder(hit) }) }
    menu.addItem(.separator())
    menu.addItem(ActionItem(ids.count == 1 ? "Delete" : "Delete \(ids.count) Notes") { actions.deleteMany(ids) })
  }
}

/// A row's frame: a thin separator inset from both edges (none under the selected row or a heading), and a solid colour
/// behind a heading so the rows scrolling under it do not show through.
private final class NoteRowView: NSTableRowView {
  static let reuse = NSUserInterfaceItemIdentifier("noteRow")
  var isHeading = false
  /// The line above a heading draws no separator (as in Apple Notes), so none shows there while rows slide past it.
  var beforeHeading = false { didSet { if beforeHeading != oldValue { needsDisplay = true } } }
  var headingPaper: NSColor? { didSet { needsDisplay = true } }
  override func drawBackground(in dirtyRect: NSRect) {
    if isHeading, let headingPaper {
      headingPaper.setFill()
      bounds.fill()
    } else {
      super.drawBackground(in: dirtyRect)
    }
  }
  override func drawSeparator(in dirtyRect: NSRect) {
    guard !isHeading, !beforeHeading, !isSelected else { return }
    let inset = Metric.gap + Metric.rowGap * 2
    let width = 1 / (window?.backingScaleFactor ?? 2)
    NSColor.separatorColor.setFill()
    NSRect(x: inset, y: bounds.maxY - width, width: bounds.width - 2 * inset, height: width).fill()
  }
}

/// A date heading.
private final class NoteHeadingCell: NSTableCellView {
  static let reuse = NSUserInterfaceItemIdentifier("heading")
  private let label = NSTextField(labelWithString: "")

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    // Bold section headings, in the main text colour (as Apple Notes draws them).
    label.font = .systemFont(ofSize: NSFont.systemFontSize + 1, weight: .bold)
    label.textColor = .labelColor
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metric.gap),
      label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Metric.gap),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }
  required init?(coder: NSCoder) { nil }

  func show(_ title: String) {
    label.stringValue = title
    setAccessibilityLabel(title)
    setAccessibilityRole(.staticText)
  }
}

/// A note: its name, a line of its text and, under them, the folders it is in.
private final class NoteCell: NSTableCellView {
  static let reuse = NSUserInterfaceItemIdentifier("note")
  private let name = NSTextField(labelWithString: "")
  private let preview = NSTextField(labelWithString: "")
  private let folders = NSTextField(labelWithString: "")
  private let placeIcon = NSImageView()
  private let placeLine = NSStackView()

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    name.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
    preview.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    preview.textColor = .secondaryLabelColor
    folders.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    // The folders were nearly invisible in dark appearance; they stay quieter than the preview, but readable.
    folders.textColor = .secondaryLabelColor
    placeIcon.symbolConfiguration = .init(pointSize: NSFont.smallSystemFontSize, weight: .regular)
    placeIcon.setAccessibilityElement(false)
    placeIcon.setContentHuggingPriority(.required, for: .horizontal)
    placeLine.setViews([placeIcon, folders], in: .leading)
    placeLine.spacing = Metric.rowGap * 2
    let stack = NSStackView(views: [name, preview, placeLine])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = Metric.rowGap
    stack.translatesAutoresizingMaskIntoConstraints = false
    for label in [name, preview, folders] {
      // A path keeps both ends: the binder that tells two apart and the book it is in.
      label.lineBreakMode = label === folders ? .byTruncatingMiddle : .byTruncatingTail
      label.maximumNumberOfLines = 1
      label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }
    // A long title gives way last: the preview and the folders truncate before it.
    name.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    addSubview(stack)
    restyle()
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metric.gap),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metric.gap),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }
  required init?(coder: NSCoder) { nil }

  /// On the accent colour (the list has the keyboard) the lines turn light; on the grey selection they keep their own colours.
  override var backgroundStyle: NSView.BackgroundStyle { didSet { restyle() } }
  private func restyle() {
    let selected = backgroundStyle == .emphasized
    name.textColor = selected ? .alternateSelectedControlTextColor : .labelColor
    preview.textColor = selected ? .alternateSelectedControlTextColor.withAlphaComponent(0.85) : .secondaryLabelColor
    folders.textColor = selected ? .alternateSelectedControlTextColor.withAlphaComponent(0.85) : .secondaryLabelColor
    placeIcon.contentTintColor = folders.textColor
  }

  func show(_ hit: NoteHit, books: Set<String>) {
    let title = hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title
    let place = NoteFolders(path: hit.meta.path)
    name.stringValue = title
    preview.stringValue = hit.preview.isEmpty ? "No additional text" : hit.preview
    folders.stringValue = place.line
    folders.toolTip = place.isEmpty ? nil : place.line
    let isBook = books.contains(place.names.joined(separator: "/"))
    placeIcon.image = NSImage(systemSymbolName: isBook ? "book.pages" : "folder", accessibilityDescription: nil)
    placeLine.isHidden = place.isEmpty
    setAccessibilityElement(true)
    setAccessibilityRole(.row)
    setAccessibilityLabel([title, preview.stringValue, place.isEmpty ? nil : (isBook ? "in book " : "in binder ") + place.line].compactMap { $0 }.joined(separator: ", "))
    setAccessibilityIdentifier("noteRow." + hit.meta.id)
  }
}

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
  var openContainer: (String) -> Void
  var newBook: (String) -> Void = { _ in }
  var newNoteHere: (String) -> Void = { _ in }
  var bookInfo: (String) -> Void = { _ in }
  /// Rename, Move To and Move Up or Down for a binder or book (the same commands the sidebar offers).
  var folderCommands: (String, Bool) -> [FolderCommand] = { _, _ in [] }
  var stickyItems: (NoteHit) -> [NSMenuItem] = { _ in [] }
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

/// Where the list was in each place and search it has shown: the first note in view and how far past it.
@MainActor final class ListMemory {
  var places: [String: ListAnchor] = [:]
  /// The binder or book row that was selected there.
  var rows: [String: String] = [:]
}

/// The note list as the system's own table: native row actions (swipe) and animated changes. The list's state is the
/// model's; this only draws the lines it is given and animates from the lines it had to the lines it has.
struct NoteListView: NSViewRepresentable {
  let rows: [ListRow]
  /// What each note row shows under and beside its title, by line id.
  let details: [String: RowDetail]
  let density: ListDensity
  let openID: String?
  let pinned: Set<String>
  /// The folders that are books, with how each looks.
  let books: [String: BookAppearance]
  /// The binders' icon colors, by path.
  var binderColors: [String: String] = [:]
  /// The window's colour for the sticky section headings, so rows never show through them.
  let paper: NSColor?
  /// Whether a note's title takes its book's color (a list across books).
  var coloredTitles = false
  let actions: NoteListActions
  /// Which place this is, to come back to the same scroll position, and what is being searched in it.
  let place: String
  let query: String
  /// What the list remembers a position by.
  var key: String { query.isEmpty ? place : place + "\n" + query }
  let memory: ListMemory
  /// True from macOS 26: the list reaches the column's top and the system keeps its first row clear of the toolbar and the
  /// header accessory. Before that it starts below the header, with an empty room first.
  var reachesTop = false
  /// False while another page covers the list, which stays built.
  var shown = true
  /// The lines the table draws: the rows, led by the empty room under the header.
  var lines: [ListRow] { reachesTop ? rows : ListRow.withLead(rows) }
  /// Told how many notes are selected.
  let selected: (Int) -> Void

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
    table.target = coordinator
    table.action = #selector(NoteListCoordinator.clicked)
    let scroll = ListScrollView()
    scroll.documentView = table
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    // Under the header accessory the system sets the top inset; before macOS 26 nothing covers the list.
    scroll.automaticallyAdjustsContentInsets = reachesTop
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    // Truly hidden, so its rows are out of the key loop and give up the keyboard. A selection does not outlast leaving.
    // A covered list is not updated: it keeps what it showed and catches up when it returns.
    guard shown else {
      guard !scroll.isHidden else { return }
      scroll.isHidden = true
      context.coordinator.remember()
      context.coordinator.forgetSelection()
      return
    }
    // Shown before the update, so the note the person was looking at can be held in place.
    let returning = scroll.isHidden
    scroll.isHidden = false
    context.coordinator.update(self, uncovered: returning)
  }

  static func dismantleNSView(_ scroll: NSScrollView, coordinator: NoteListCoordinator) {
    coordinator.remember()
    coordinator.forgetSelection()
  }
}

/// The list's scroll view. A place in the list is kept as the content's distance under the line below the header (`place`, 0 at
/// the top), not as an origin. The system sets the header's inset, and the view's size, only after the list is placed, and when
/// either changes AppKit moves the origin itself: it takes the inset change off the origin once `tile()` has returned, and it
/// clamps a place the document could not yet reach when the view is resized. Neither is the person scrolling, so both are put
/// right from `place`, and only a scroll that is not one of them is remembered as the new place.
@MainActor final class ListScrollView: NSScrollView {
  private var place: CGFloat = 0
  /// The inset and view size `place` was last applied under, and the origin that left.
  private var inset: CGFloat = 0
  private var size = NSSize.zero
  private var applied: CGFloat = 0
  /// True while `apply()` moves the clip view: the bounds notification can arrive inside it, before `applied` is updated.
  private var applying = false
  /// True from the moment the inset or the size changed until the next layout has put the place back. AppKit's own move comes in
  /// between, after `tile()` and outside `apply()`, so without the mark it would be read as the person scrolling. The change
  /// asks for that layout, so the mark cannot stay set.
  private var settling = false
  nonisolated(unsafe) private var watch: NSObjectProtocol?

  override init(frame: NSRect) {
    super.init(frame: frame)
    contentView.postsBoundsChangedNotifications = true
    watch = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: contentView, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.noteScrolled() }
    }
  }

  @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a nib") }

  deinit { if let watch { NotificationCenter.default.removeObserver(watch) } }

  /// Puts `place` under the header. It is kept as asked, even where the document is not yet long enough or the inset not yet
  /// set, and applied again when the inset or the size arrives.
  func show(place: CGFloat) {
    self.place = place
    apply()
  }

  private func apply() {
    applying = true
    defer { applying = false }
    inset = contentInsets.top
    size = contentSize
    let clip = contentView
    var bounds = clip.bounds
    bounds.origin.y = ListTop.origin(place: place, inset: inset)
    clip.scroll(to: clip.constrainBoundsRect(bounds).origin)
    reflectScrolledClipView(clip)
    applied = clip.bounds.origin.y
  }

  /// The person scrolled: that is the place now.
  private func noteScrolled() {
    guard !applying, !settling, contentSize == size else { return }
    let origin = contentView.bounds.origin.y
    guard abs(contentInsets.top - inset) < 0.5, abs(origin - applied) >= 0.5 else { return }
    place = ListTop.place(origin: origin, inset: inset)
    applied = origin
  }

  private func settle() {
    guard abs(contentInsets.top - inset) >= 0.5 || contentSize != size else { return }
    settling = true
    apply()
    needsLayout = true
  }

  override func tile() { super.tile(); settle() }

  override func layout() {
    super.layout()
    settle()
    // Once more, after whatever AppKit did when the inset or the size changed.
    if settling {
      apply()
      settling = false
    }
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
  /// A saved position whose note had not been listed yet: a cleared search shows its results for a moment longer.
  private var pending: ListAnchor?

  /// `uncovered`: the list was just covered, so what changed meanwhile appears at once, with no fade or moving rows.
  func update(_ new: NoteListView, uncovered: Bool = false) {
    let old = view
    let keepSelection = old?.openID == new.openID && rows != new.lines && !selectedNoteIDs.isEmpty
    let moved = old.map { $0.place != new.place || $0.query != new.query } == true
    if moved {
      remember()
      pending = nil
      // A chosen place fades in; typing a query, filtering and refreshing never do.
      if !uncovered, old?.place != new.place, let scroll = table?.enclosingScrollView { Motion.arrive(scroll) }
    }
    // Away from the top, the note the person is looking at stays where it is while others come and go around it.
    let held = moved ? nil : anchor(staying: new.lines)
    let container = selectedContainer?.path
    let before = rows
    view = new
    paper = new.paper
    table?.onReturn = { [weak self] in
      // Return goes into the binder or book under the keyboard, else to the note.
      if let self, let path = self.container(at: self.table?.selectedRow ?? -1) { new.actions.openContainer(path) } else { new.actions.focusNote() }
    }
    apply(new.lines, still: uncovered)
    if let old, let table { restyle(table, from: old, to: new) }
    // The first heading is the taller one: when another line takes the first place, the two rows swap heights.
    if new.reachesTop, let table, before.first?.id != rows.first?.id, !rows.isEmpty {
      let first = IndexSet(0..<min(2, rows.count))
      table.reloadData(forRowIndexes: first, columnIndexes: [0])
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0
        table.noteHeightOfRows(withIndexesChanged: first)
      }
    }
    // A binder or book row the person is on stays through other changes; Back returns to the one they left from.
    // A search's position comes back only on arriving from another place (Back), not while typing.
    let returning = old == nil || (moved && (new.query.isEmpty || old?.place != new.place))
    let row = ListRow.keptContainer(
      returning: returning, remembered: new.memory.rows[new.key], moved: moved, openChanged: old?.openID != new.openID, selected: container)
    if let row, let index = rows.firstIndex(where: { $0.container?.path == row }) {
      syncing = true
      table?.selectRowIndexes([index], byExtendingSelection: false)
      syncing = false
    } else if !keepSelection || selectedNoteIDs.isEmpty {
      select(new.openID)
    }
    let open = new.openID.map { "n-" + $0 }
    let saved = returning ? new.memory.places[new.key] : (moved ? nil : pending)
    switch ListScroll.after(
      moved: moved, openChanged: old != nil && old?.openID != new.openID,
      openAppeared: old != nil && !before.contains { $0.id == open },
      openShown: rows.contains { $0.id == open }, saved: saved != nil)
    {
    case .follow:
      pending = nil
      if let index = rows.firstIndex(where: { $0.id == open }) { table?.scrollRowToVisible(index) }
    case .saved:
      // Kept for one more change of rows when its note is not listed yet.
      if let saved, scroll(to: saved) { pending = nil } else { pending = moved || before == rows ? saved : nil }
    case .top: scrollToTop()
    case .held: if let held { scroll(to: held) }
    }
    reportSelection()
  }

  /// Redraws the rows whose details changed; books and density change every row.
  private func restyle(_ table: NSTableView, from old: NoteListView, to new: NoteListView) {
    let all = old.books != new.books || old.density != new.density || old.coloredTitles != new.coloredTitles || old.paper != new.paper
    let changed = IndexSet(rows.indices.filter { all || old.details[rows[$0].id] != new.details[rows[$0].id] })
    guard !changed.isEmpty else { return }
    for index in changed { (table.rowView(atRow: index, makeIfNecessary: false) as? NoteRowView)?.tint = tint(at: index) }
    table.reloadData(forRowIndexes: changed, columnIndexes: [0])
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0
      table.noteHeightOfRows(withIndexesChanged: changed)
    }
  }

  // MARK: Keeping the person's place

  /// The first note wholly in view that `next` still has unchanged, unless the list is at its top. Its offset is measured from
  /// the line under the header, so it does not depend on the inset the list happens to have when it is placed.
  private func anchor(staying next: [ListRow]? = nil) -> ListAnchor? {
    guard let table, let clip = table.enclosingScrollView?.contentView else { return nil }
    let top = ListTop.place(origin: clip.bounds.minY, inset: table.enclosingScrollView?.contentInsets.top ?? 0)
    guard top > 1 else { return nil }
    let visible = table.rows(in: table.visibleRect)
    let unchanged = next.map { rows in Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
    for index in visible.lowerBound..<visible.upperBound where rows.indices.contains(index) && rows[index].hit != nil {
      let row = rows[index], frame = table.rect(ofRow: index)
      guard frame.minY >= top, unchanged.map({ $0[row.id] == row }) ?? true else { continue }
      return ListAnchor(id: row.id, offset: frame.minY - top)
    }
    return nil
  }

  /// False when the anchored note is not in the list.
  @discardableResult private func scroll(to anchor: ListAnchor) -> Bool {
    guard let table, let index = rows.firstIndex(where: { $0.id == anchor.id }) else { return false }
    (table.enclosingScrollView as? ListScrollView)?.show(place: table.rect(ofRow: index).minY - anchor.offset)
    return true
  }

  private func scrollToTop() {
    (table?.enclosingScrollView as? ListScrollView)?.show(place: 0)
  }

  func remember() {
    guard let view else { return }
    view.memory.places[view.key] = pending ?? anchor()
    view.memory.rows[view.key] = selectedContainer?.path
  }

  func forgetSelection() { view?.selected(0) }

  private func reportSelection() { view?.selected(selectedNoteIDs.count) }

  /// Takes the table from the old lines to the new ones with row changes, never a whole reload (the first fill apart).
  private func apply(_ new: [ListRow], still uncovered: Bool) {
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
      let still = uncovered || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      NSAnimationContext.beginGrouping()
      defer { NSAnimationContext.endGrouping() }
      if still { NSAnimationContext.current.duration = 0 }
      table.beginUpdates()
      // Steps that touch neighbouring rows go together, so a long list appearing or going is one change.
      var steps = change.steps[...]
      while let step = steps.popFirst() {
        switch step {
        case .remove(let first):
          var indexes = IndexSet(integer: first), last = first
          while case .remove(let next)? = steps.first, next == last - 1 { indexes.insert(next); last = next; steps.removeFirst() }
          // No effect of its own: the rows below close the gap once.
          table.removeRows(at: indexes, withAnimation: [])
        case .move(let from, let to): table.moveRow(at: from, to: to)
        case .insert(let first):
          var indexes = IndexSet(integer: first), last = first
          while case .insert(let next)? = steps.first, next == last + 1 { indexes.insert(next); last = next; steps.removeFirst() }
          table.insertRows(at: indexes, withAnimation: [])
        }
      }
      table.endUpdates()
    }
    // What follows each visible line may have changed.
    table.enumerateAvailableRowViews { view, index in
      guard let row = view as? NoteRowView else { return }
      row.beforeHeading = new.indices.contains(index + 1) && new[index + 1].isHeading
    }
    // A line that stayed but reads differently (a new title or preview) is redrawn alone.
    let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let changed = IndexSet(new.indices.filter { index in before[new[index].id].map { $0 != new[index] } ?? false })
    if !changed.isEmpty {
      table.reloadData(forRowIndexes: changed, columnIndexes: [0])
      table.noteHeightOfRows(withIndexesChanged: changed)
    }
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

  private func container(at row: Int) -> String? {
    rows.indices.contains(row) ? rows[row].container?.path : nil
  }

  /// A click goes into a binder or book; one with a modifier is only extending a selection.
  @objc func clicked() {
    guard let table, NSApp.currentEvent?.modifierFlags.intersection([.command, .shift, .control]).isEmpty != false,
      let path = container(at: table.clickedRow)
    else { return }
    view?.actions.openContainer(path)
  }

  /// The binder or book row selected, if one is.
  var selectedContainer: ContainerRow? {
    guard let row = table?.selectedRow, rows.indices.contains(row) else { return nil }
    return rows[row].container
  }

  /// The notes selected, in row order.
  var selectedNoteIDs: [String] {
    table?.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].hit?.meta.id : nil } ?? []
  }

  // MARK: Data

  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

  func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
    rows.indices.contains(row) && rows[row].isHeading
  }

  func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
    rows.indices.contains(row) && rows[row].isSelectable
  }

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    guard rows.indices.contains(row) else { return Metric.listRow.heading }
    if case .lead = rows[row] { return Metric.listLead }
    guard !rows[row].isHeading else { return ListHeading.height }
    if rows[row].container != nil { return NoteCell.height(RowDetail(), compact: true) }
    return NoteCell.height(view?.details[rows[row].id] ?? RowDetail(), compact: view?.density == .compact)
  }

  func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
    let view = tableView.makeView(withIdentifier: NoteRowView.reuse, owner: nil) as? NoteRowView ?? NoteRowView()
    view.identifier = NoteRowView.reuse
    let isHeading = rows.indices.contains(row) && rows[row].isHeading
    view.isHeading = isHeading
    view.isLead = rows.indices.contains(row) && rows[row] == .lead
    view.setAccessibilityElement(!view.isLead)
    view.tint = tint(at: row)
    view.beforeHeading = rows.indices.contains(row + 1) && rows[row + 1].isHeading
    return view
  }

  /// A sticky's row carries its paper.
  private func tint(at row: Int) -> NSColor? {
    guard rows.indices.contains(row), let sticky = view?.details[rows[row].id]?.sticky else { return nil }
    return NSColor(hex: sticky.css)
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    guard rows.indices.contains(row) else { return nil }
    switch rows[row] {
    case .lead: return nil
    case .heading(let id, let title, let count):
      let cell = tableView.makeView(withIdentifier: NoteHeadingCell.reuse, owner: nil) as? NoteHeadingCell ?? NoteHeadingCell()
      // A book's group carries the book's symbol and color; other groups are words only.
      cell.show(HeadingCount(title: title, count: count), book: id.hasPrefix("book-") ? view?.books[String(id.dropFirst("book-".count))] : nil)
      return cell
    case .container(let child):
      let cell = tableView.makeView(withIdentifier: ContainerCell.reuse, owner: nil) as? ContainerCell ?? ContainerCell()
      cell.show(child, look: view?.books[child.path], binderColor: view?.binderColors[child.path])
      return cell
    case .note(let hit):
      let cell = tableView.makeView(withIdentifier: NoteCell.reuse, owner: nil) as? NoteCell ?? NoteCell()
      cell.show(hit, detail: view?.details[rows[row].id] ?? RowDetail(), books: view?.books ?? [:], coloredTitle: view?.coloredTitles == true, paper: view?.paper)
      return cell
    }
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    reportSelection()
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
    // A folder drag that was never closed must not outlive the start of a note drag.
    FolderDragSession.shared.end()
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
        // A note whose file has no id yet is given that one line when it is pinned.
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
    guard let table, let view, rows.indices.contains(table.clickedRow) else { return }
    if let row = rows[table.clickedRow].container {
      // Selected first, so Back returns to this row.
      let index = table.clickedRow
      menu.addItem(ActionItem(row.isBook ? "Open Notebook" : "Open Section", symbol: view.books[row.path]?.systemName ?? "folder") { [weak table] in
        table?.selectRowIndexes([index], byExtendingSelection: false)
        view.actions.openContainer(row.path)
      })
      menu.addItem(ActionItem("New Note Here", symbol: "square.and.pencil") { view.actions.newNoteHere(row.path) })
      if !row.isBook { menu.addItem(ActionItem("New Notebook…", symbol: "book.pages") { view.actions.newBook(row.path) }) }
      menu.addItem(ActionItem(row.isBook ? "Notebook Info…" : "Section Info…", symbol: "info.circle") { view.actions.bookInfo(row.path) })
      menu.addItem(.separator())
      for command in view.actions.folderCommands(row.path, row.isBook) {
        let item = ActionItem(command.title, symbol: command.symbol, run: command.run)
        item.available = { command.enabled }
        menu.addItem(item)
      }
      return
    }
    guard let hit = rows[table.clickedRow].hit else { return }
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
        let title = view.books[place.names.joined(separator: "/")] != nil ? "Show in Notebook" : "Show in Section"
        menu.addItem(ActionItem(title) { actions.showInBinder(hit) })
      }
      menu.addItem(ActionItem("Move To…") { actions.move(hit) })
      for item in actions.stickyItems(hit) { menu.addItem(item) }
      menu.addItem(ActionItem("Note Info") { actions.noteInfo(hit) })
    }
    let allPinned = ids.allSatisfy { view.pinned.contains($0) }
    let pin = ActionItem(allPinned ? "Unpin" : "Pin") { actions.setPinnedMany(ids, !allPinned) }
    pin.isEnabled = hits.count == ids.count
    menu.addItem(pin)
    if ids.count == 1 { menu.addItem(ActionItem("Show in Finder") { actions.showInFinder(hit) }) }
    menu.addItem(.separator())
    menu.addItem(ActionItem(ids.count == 1 ? "Delete" : "Delete \(ids.count) Notes") { actions.deleteMany(ids) })
  }
}

/// A row's frame: a thin separator inset from both edges (none under the selected row or the row before a heading). A heading
/// is the system's group row, with the system's edge under it while it floats and this row's line at rest.
class NoteRowView: NSTableRowView {
  class var reuse: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier("noteRow") }
  var isHeading = false
  /// The empty room under the header: nothing is drawn, and it is not there for VoiceOver.
  var isLead = false
  /// The line above a heading draws no separator (as in Apple Notes), so none shows there while rows slide past it.
  var beforeHeading = false { didSet { if beforeHeading != oldValue { needsDisplay = true } } }
  var tint: NSColor? { didSet { needsDisplay = true } }
  override var isSelected: Bool { didSet { needsDisplay = true } }
  override var isFloating: Bool { didSet { if isFloating != oldValue { needsDisplay = true } } }
  override func drawBackground(in dirtyRect: NSRect) {
    if isLead { return }
    super.drawBackground(in: dirtyRect)
    if isHeading {
      // The table never asks a group row to draw its separator, so the line under a heading is drawn here. While the
      // heading floats the system draws its own edge.
      if !isFloating { drawLine() }
      return
    }
    // The paper gives way to the system's selection, and to a person who asked for more contrast.
    guard let tint, !isSelected, !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast else { return }
    let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    tint.withAlphaComponent(dark ? Metric.stickyWash.dark : Metric.stickyWash.light).setFill()
    NSBezierPath(roundedRect: bounds.insetBy(dx: Metric.gap, dy: 1), xRadius: Metric.corner, yRadius: Metric.corner).fill()
  }
  /// Rows only. A note before a heading has no line.
  override func drawSeparator(in dirtyRect: NSRect) {
    guard !isLead, !isHeading, !beforeHeading, !isSelected else { return }
    drawLine()
  }
  /// The thin line along the bottom, the same under a row and under a heading.
  private func drawLine() {
    let inset = Metric.gap + Metric.rowGap * 2
    ListHeading.drawRule(in: bounds.insetBy(dx: inset, dy: 0), scale: window?.backingScaleFactor ?? 2)
  }
}

/// A date heading, and a group of tasks.
final class NoteHeadingCell: NSTableCellView {
  static let reuse = NSUserInterfaceItemIdentifier("heading")
  private let label = NSTextField(labelWithString: "")
  private let symbol = NSImageView()
  /// A heading that collapses: its arrow, and a clear button over the words and the arrow.
  private let arrow = NSImageView()
  private let press = NSButton()
  private var toggle: () -> Void = {}

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    // A small, quiet section label (as Apple Notes draws its date groups): semibold, secondary colour.
    label.font = .systemFont(ofSize: ListHeading.fontSize, weight: .semibold)
    label.textColor = .secondaryLabelColor
    label.lineBreakMode = .byTruncatingMiddle
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    symbol.setAccessibilityElement(false)
    symbol.setContentHuggingPriority(.required, for: .horizontal)
    arrow.setAccessibilityElement(false)
    arrow.contentTintColor = .tertiaryLabelColor
    arrow.setContentHuggingPriority(.required, for: .horizontal)
    let line = NSStackView(views: [symbol, label, arrow])
    line.spacing = Metric.headingSymbolGap
    line.translatesAutoresizingMaskIntoConstraints = false
    addSubview(line)
    press.title = ""
    press.isBordered = false
    press.isTransparent = true
    press.target = self
    press.action = #selector(pressed)
    press.translatesAutoresizingMaskIntoConstraints = false
    addSubview(press)
    NSLayoutConstraint.activate([
      press.leadingAnchor.constraint(equalTo: line.leadingAnchor),
      press.trailingAnchor.constraint(equalTo: line.trailingAnchor),
      press.topAnchor.constraint(equalTo: topAnchor),
      press.bottomAnchor.constraint(equalTo: bottomAnchor),
      line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: ListHeading.margin),
      line.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -ListHeading.margin),
      line.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }
  required init?(coder: NSCoder) { nil }

  @objc private func pressed() { toggle() }

  /// `overdue` draws it in red. `expanded` is nil for a heading that does not collapse.
  func show(
    _ heading: HeadingCount, book: BookAppearance?, unit: (one: String, many: String) = ("note", "notes"),
    overdue: Bool = false, expanded: Bool? = nil, toggle: @escaping () -> Void = {}
  ) {
    // The word keeps the label's colour; the number is lighter.
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = label.lineBreakMode
    let text = NSMutableAttributedString(string: heading.text, attributes: [
      .font: label.font as Any, .foregroundColor: overdue ? NSColor.systemRed : .secondaryLabelColor, .paragraphStyle: style,
    ])
    text.addAttribute(
      .foregroundColor, value: overdue ? NSColor.systemRed.withAlphaComponent(Metric.faded) : .tertiaryLabelColor, range: heading.numberRange)
    label.attributedStringValue = text
    symbol.isHidden = book == nil
    symbol.image = book?.image()
    symbol.contentTintColor = book?.nsColor ?? .secondaryLabelColor
    arrow.isHidden = expanded == nil
    press.isHidden = expanded == nil
    self.toggle = toggle
    let spoken = (book == nil ? "" : "Notebook ") + heading.spoken(unit: unit)
    if let expanded {
      arrow.image = NSImage(systemSymbolName: expanded ? "chevron.down" : "chevron.right", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: ListHeading.fontSize, weight: .semibold))
      press.setAccessibilityLabel(spoken)
      press.setAccessibilityValue(expanded ? "Expanded" : "Collapsed")
    }
    // The button speaks for a heading that collapses.
    setAccessibilityElement(expanded == nil)
    setAccessibilityLabel(spoken)
    setAccessibilityRole(.staticText)
  }
}

/// A binder or book inside the one on screen: its symbol, name, how many notes, and that it opens.
private final class ContainerCell: NSTableCellView {
  static let reuse = NSUserInterfaceItemIdentifier("container")
  private let symbol = NSImageView()
  private let name = NSTextField(labelWithString: "")
  private let count = NSTextField(labelWithString: "")

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    name.font = .systemFont(ofSize: NSFont.systemFontSize)
    name.lineBreakMode = .byTruncatingTail
    name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    count.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    count.textColor = .secondaryLabelColor
    symbol.contentTintColor = .secondaryLabelColor
    let chevron = NSImageView(image: NSImage(systemSymbolName: "chevron.forward", accessibilityDescription: nil) ?? NSImage())
    chevron.contentTintColor = .tertiaryLabelColor
    let line = NSStackView(views: [symbol, name, NSView(), count, chevron])
    line.spacing = Metric.gap
    line.translatesAutoresizingMaskIntoConstraints = false
    addSubview(line)
    NSLayoutConstraint.activate([
      line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metric.gap),
      line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metric.gap),
      line.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }
  required init?(coder: NSCoder) { nil }

  private var ink: NSColor?

  override var backgroundStyle: NSView.BackgroundStyle { didSet { tint() } }

  private func tint() {
    symbol.contentTintColor = backgroundStyle == .emphasized ? .alternateSelectedControlTextColor : ink ?? .secondaryLabelColor
  }

  func show(_ row: ContainerRow, look: BookAppearance?, binderColor: String?) {
    symbol.image = look?.image() ?? NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
    ink = look?.nsColor ?? BookAppearance.binderColor(binderColor)
    tint()
    name.stringValue = row.name
    count.stringValue = "\(row.count)"
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel("\(row.isBook ? "Notebook" : "Section") \(row.name), \(row.count) \(row.count == 1 ? "note" : "notes")")
  }
}

/// A note: its name and date, then a line of its text and the folders it is in, each only when it says something.
private final class NoteCell: NSTableCellView {
  static let reuse = NSUserInterfaceItemIdentifier("note")
  private let name = NSTextField(labelWithString: "")
  private let date = NSTextField(labelWithString: "")
  private let pinMark = NSImageView()
  private let stickyMark = NSImageView()
  private let preview = NSTextField(labelWithString: "")
  /// A task preview's small marks and its one date, after the words; the words shorten first.
  private let bell = NSImageView(), again = NSImageView()
  private let taskDate = NSTextField(labelWithString: "")
  private let previewLine = NSStackView()
  private let folders = NSTextField(labelWithString: "")
  private let placeIcon = NSImageView()
  private let placeLine = NSStackView()
  private let titleLine = NSStackView()

  private static let titleFont = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
  private static let detailFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)

  private static let lineHeights: (title: CGFloat, detail: CGFloat) = {
    let layout = NSLayoutManager()
    return (layout.defaultLineHeight(for: titleFont), layout.defaultLineHeight(for: detailFont))
  }()

  /// The row's height for what it shows, from the fonts, so it follows the text size.
  static func height(_ detail: RowDetail, compact: Bool) -> CGFloat {
    let line = lineHeights.detail + Metric.rowGap
    let more = (detail.excerpt == nil ? 0 : 1) + (detail.location.isEmpty ? 0 : 1)
    let padding = compact ? Metric.listRow.compactPadding : Metric.listRow.padding
    return ceil(lineHeights.title + CGFloat(more) * line + 2 * padding)
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    name.font = Self.titleFont
    date.font = Self.detailFont
    preview.font = Self.detailFont
    folders.font = Self.detailFont
    stickyMark.image = NSImage(systemSymbolName: "note", accessibilityDescription: nil)
    bell.image = NSImage(systemSymbolName: "bell.fill", accessibilityDescription: nil)
    again.image = NSImage(systemSymbolName: "repeat", accessibilityDescription: nil)
    taskDate.font = Self.detailFont
    for icon in [placeIcon, pinMark, stickyMark, bell, again] {
      icon.symbolConfiguration = .init(pointSize: NSFont.smallSystemFontSize, weight: .regular)
      icon.setAccessibilityElement(false)
      icon.setContentHuggingPriority(.required, for: .horizontal)
    }
    pinMark.image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: nil)
    placeLine.setViews([placeIcon, folders], in: .leading)
    placeLine.spacing = Metric.rowGap * 2
    titleLine.setViews([stickyMark, name], in: .leading)
    titleLine.setViews([pinMark, date], in: .trailing)
    titleLine.spacing = Metric.rowGap * 2
    titleLine.distribution = .gravityAreas
    previewLine.setViews([preview, bell, again, taskDate], in: .leading)
    previewLine.spacing = Metric.rowGap * 2
    previewLine.distribution = .gravityAreas
    previewLine.setCustomSpacing(Metric.rowGap * 3, after: preview)
    taskDate.setContentCompressionResistancePriority(.required, for: .horizontal)
    let stack = NSStackView(views: [titleLine, previewLine, placeLine])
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
    date.setContentCompressionResistancePriority(.required, for: .horizontal)
    addSubview(stack)
    restyle()
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Metric.gap),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metric.gap),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
      titleLine.widthAnchor.constraint(equalTo: stack.widthAnchor),
      previewLine.widthAnchor.constraint(equalTo: stack.widthAnchor),
    ])
  }
  required init?(coder: NSCoder) { nil }

  /// The date gives way before the title is crowded.
  private var hasDate = false
  override func layout() {
    let width = bounds.width - 2 * Metric.gap
    let crowded = width - date.intrinsicContentSize.width < min(Metric.rowTitle, name.intrinsicContentSize.width)
    let hide = !hasDate || crowded
    if date.isHidden != hide { date.isHidden = hide }
    super.layout()
  }

  /// On the accent colour (the list has the keyboard) the lines turn light; on the grey selection they keep their own colours.
  override var backgroundStyle: NSView.BackgroundStyle { didSet { restyle() } }
  private func restyle() {
    let selected = backgroundStyle == .emphasized
    let quiet: NSColor = selected ? .alternateSelectedControlTextColor.withAlphaComponent(Metric.quietSelected) : .secondaryLabelColor
    name.textColor = selected ? .alternateSelectedControlTextColor : titleInk ?? .labelColor
    for label in [date, preview, taskDate, folders] { label.textColor = quiet }
    for icon in [pinMark, bell, again] { icon.contentTintColor = quiet }
    placeIcon.contentTintColor = selected ? quiet : placeInk ?? quiet
  }

  private var placeInk: NSColor?
  /// The title's color when it takes its book's: nil for a plain title.
  private var titleInk: NSColor?

  private static let folderSymbol = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)

  func show(_ hit: NoteHit, detail: RowDetail, books: [String: BookAppearance], coloredTitle: Bool, paper: NSColor?) {
    let title = detail.title ?? (hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title)
    let place = detail.location.joined(separator: " › ")
    let path = NoteFolders(path: hit.meta.path)
    let look = books[path.names.joined(separator: "/")]
    let isBook = look != nil
    name.stringValue = title
    date.stringValue = detail.date ?? ""
    hasDate = detail.date != nil
    pinMark.isHidden = !detail.pinMark
    stickyMark.isHidden = detail.sticky == nil
    preview.stringValue = detail.excerpt ?? ""
    previewLine.isHidden = detail.excerpt == nil
    bell.isHidden = detail.task?.reminder != true
    again.isHidden = detail.task?.repeats != true
    taskDate.stringValue = detail.task?.date ?? ""
    taskDate.isHidden = detail.task?.date == nil
    folders.stringValue = place
    placeIcon.image = look?.image(pointSize: NSFont.smallSystemFontSize) ?? Self.folderSymbol
    placeInk = look?.nsColor
    // A sticky's own paper, and a note outside a book, keep a plain title.
    titleInk = coloredTitle && detail.sticky == nil ? look?.titleColor(paper: paper) : nil
    restyle()
    placeLine.isHidden = detail.location.isEmpty
    // The full title and path, when the row has cut or left them out.
    toolTip = path.isEmpty ? title : title + "\n" + path.line
    needsLayout = true
    setAccessibilityElement(true)
    setAccessibilityRole(.row)
    setAccessibilityLabel([
      title, detail.sticky == nil ? nil : "sticky", detail.pinMark ? "pinned" : nil, detail.excerpt, detail.task.map(\.spoken).flatMap { $0.isEmpty ? nil : $0 }, detail.date.map { (detail.dateIsCreated ? "created " : "edited ") + $0 },
      path.isEmpty ? nil : (isBook ? "in notebook " : "in section ") + path.line,
    ].compactMap { $0 }.joined(separator: ", "))
    setAccessibilityIdentifier("noteRow." + hit.meta.id)
  }
}

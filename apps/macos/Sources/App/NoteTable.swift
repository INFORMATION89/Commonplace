import AppKit
import CommonplaceCore
import SwiftUI

/// What the list's rows can do; the model does it.
struct NoteListActions {
  var open: (String) -> Void
  var rename: (String) -> Void
  var setPinned: (String, Bool) -> Void
  var delete: (String) -> Void
  var showInFinder: (NoteHit) -> Void
  var focusNote: () -> Void
}

/// The table, with what the self-test needs to see: how often it was reloaded whole, and the keys a list takes.
final class NoteTableView: NSTableView {
  /// Whole reloads so far. A pin, an unpin, a delete or a search changes rows one at a time and never reloads.
  private(set) var reloads = 0
  var onReturn: () -> Void = {}
  /// Gives the swipe first look at a scroll; true when it took the event.
  var swipe: (NSEvent) -> Bool = { _ in false }
  weak var swiper: SwipeController?
  override func scrollWheel(with event: NSEvent) {
    if !swipe(event) { super.scrollWheel(with: event) }
  }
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
    table.allowsMultipleSelection = false
    table.floatsGroupRows = true
    table.intercellSpacing = .zero
    table.backgroundColor = .clear
    table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    table.setAccessibilityIdentifier("noteList")
    table.setAccessibilityLabel("Notes")
    let coordinator = context.coordinator
    coordinator.table = table
    coordinator.setUpSwipe(table)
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
    view = new
    paper = new.paper
    table?.onReturn = new.actions.focusNote
    apply(new.rows)
    select(new.openID)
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
    swipe.reset()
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
          table.removeRows(at: indexes, withAnimation: [.slideUp, .effectFade])
        case .move(let from, let to): table.moveRow(at: from, to: to)
        case .insert(let first):
          var indexes = IndexSet(integer: first), last = first
          while case .insert(let next)? = steps.first, next == last + 1 { indexes.insert(next); last = next; steps.removeFirst() }
          table.insertRows(at: indexes, withAnimation: [.slideDown, .effectFade])
        }
      }
      table.endUpdates()
    }
    // What follows each visible line may have changed.
    table.enumerateAvailableRowViews { view, row in
      (view as? NoteRowView)?.beforeHeading = new.indices.contains(row + 1) && new[row + 1].hit == nil
    }
    // A line that stayed but reads differently (a new title or preview) is redrawn alone.
    let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let changed = IndexSet(new.indices.filter { index in before[new[index].id].map { $0 != new[index] } ?? false })
    if !changed.isEmpty { table.reloadData(forRowIndexes: changed, columnIndexes: [0]) }
  }

  private func select(_ id: String?) {
    guard let table else { return }
    let wanted = id.flatMap { id in rows.firstIndex { $0.hit?.meta.id == id } }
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
    // VoiceOver reaches every swipe action as a custom action of the row.
    view.setAccessibilityCustomActions(
      isHeading ? [] : [SwipeSide.trailing, .leading].flatMap { swipeSpecs(row: row, side: $0) }.map { spec in
        NSAccessibilityCustomAction(name: spec.title) { spec.run(); return true }
      })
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
      cell.show(hit)
      return cell
    }
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard !syncing, let table, table.selectedRow >= 0, rows.indices.contains(table.selectedRow),
      let id = rows[table.selectedRow].hit?.meta.id
    else { return }
    view?.actions.open(id)
  }

  // MARK: Row actions (our own swipe)

  /// The actions chosen in Settings for a side of a note's row, the first being the one a full swipe runs.
  private func swipeSpecs(row: Int, side: SwipeSide) -> [SwipeSpec] {
    guard let hit = rows.indices.contains(row) ? rows[row].hit : nil, let view else { return [] }
    let key = side == .leading ? AppConfig.swipeKeys.leading : AppConfig.swipeKeys.trailing
    let fallback = side == .leading ? AppConfig.swipeDefaults.leading : AppConfig.swipeDefaults.trailing
    let chosen = SwipeActions.parse(UserDefaults.standard.string(forKey: key) ?? fallback)
    let id = hit.meta.id
    let isPinned = view.pinned.contains(id)
    return chosen.compactMap { action in
      switch action {
      case .delete:
        // The buttons' colours are set here, not left to the system.
        return SwipeSpec(title: "Delete", symbol: "trash", color: .systemRed) { view.actions.delete(id) }
      case .pin:
        // A note whose file has no id of its own yet cannot be pinned until it is first edited.
        guard isPinned || hit.meta.hasStableId else { return nil }
        return SwipeSpec(title: isPinned ? "Unpin" : "Pin", symbol: isPinned ? "pin.slash" : "pin", color: .systemOrange) { view.actions.setPinned(id, !isPinned) }
      case .rename:
        return SwipeSpec(title: "Rename", symbol: "pencil", color: .systemBlue) { view.actions.rename(id) }
      case .finder:
        return SwipeSpec(title: "Show in Finder", symbol: "folder", color: .systemGray) { view.actions.showInFinder(hit) }
      }
    }
  }
  func setUpSwipe(_ table: NoteTableView) {
    swipe.table = table
    table.swiper = swipe
    swipe.specs = { [weak self] row, side in self?.swipeSpecs(row: row, side: side) ?? [] }
    swipe.watch()
    table.swipe = { [weak self] event in self?.swipe.handle(event) ?? false }
  }
  let swipe = SwipeController()

  // MARK: Right-click

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    guard let table, let view, rows.indices.contains(table.clickedRow), let hit = rows[table.clickedRow].hit else { return }
    let id = hit.meta.id
    let actions = view.actions
    menu.addItem(ActionItem("Open") { actions.open(id) })
    menu.addItem(ActionItem("Rename") { actions.rename(id) })
    let isPinned = view.pinned.contains(id)
    let pin = ActionItem(isPinned ? "Unpin" : "Pin") { actions.setPinned(id, !isPinned) }
    pin.isEnabled = isPinned || hit.meta.hasStableId
    menu.addItem(pin)
    menu.addItem(ActionItem("Show in Finder") { actions.showInFinder(hit) })
    menu.addItem(.separator())
    menu.addItem(ActionItem("Delete") { actions.delete(id) })
  }
}

/// A row's frame: a thin separator inset from both edges (none under the selected row or a heading), and a solid colour
/// behind a heading so the rows scrolling under it do not show through.
final class NoteRowView: NSTableRowView {
  static let reuse = NSUserInterfaceItemIdentifier("noteRow")
  var isHeading = false
  /// The line above a heading draws no separator (as in Apple Notes), so none shows there while rows slide past it.
  var beforeHeading = false { didSet { if beforeHeading != oldValue { needsDisplay = true } } }
  var headingPaper: NSColor? { didSet { needsDisplay = true } }

  // MARK: Swipe

  /// How far the row's content is drawn from rest: negative to the left (the trailing buttons show).
  private(set) var swipeOffset: CGFloat = 0
  private(set) var activeSide: SwipeSide?
  private var group: SwipeGroup?
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = true
  }
  required init?(coder: NSCoder) { nil }
  private var content: NSView? { subviews.first { $0 is NSTableCellView } }

  /// Shows the buttons for a side (replacing the other side's).
  func showSwipe(_ side: SwipeSide, _ specs: [SwipeSpec], done: @escaping () -> Void) {
    group?.removeFromSuperview()
    activeSide = side
    guard !specs.isEmpty else { group = nil; return }
    let next = SwipeGroup(specs: specs, done: done)
    addSubview(next, positioned: .below, relativeTo: content)
    group = next
  }
  /// Draws the content moved to `x`; the buttons come in behind it from the edge, fading in over `AppConfig.swipe.fadeWidth`.
  func moveContent(to x: CGFloat) {
    swipeOffset = x
    content?.wantsLayer = true
    content?.layer?.transform = CATransform3DMakeTranslation(x, 0, 0)
    guard let group, let side = activeSide else { return }
    let reach = CGFloat(group.specs.count) * Metric.swipeButton
    let width = max(reach, abs(x))
    group.frame = NSRect(x: side == .trailing ? bounds.width - abs(x) : x - width, y: 0, width: width, height: bounds.height)
    group.needsLayout = true
    group.alphaValue = min(1, abs(x) / AppConfig.swipe.fadeWidth)
    group.isHidden = abs(x) < AppConfig.swipe.rest
  }
  func resetSwipe() {
    moveContent(to: 0)
    group?.removeFromSuperview()
    group = nil
    activeSide = nil
  }
  func buttonsContain(_ point: NSPoint) -> Bool { group.map { !$0.isHidden && $0.frame.contains(point) } ?? false }
  override func prepareForReuse() {
    super.prepareForReuse()
    resetSwipe()
  }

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

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    name.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
    preview.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    preview.textColor = .secondaryLabelColor
    folders.font = .systemFont(ofSize: NSFont.smallSystemFontSize - 1)
    folders.textColor = .tertiaryLabelColor
    let stack = NSStackView(views: [name, preview, folders])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = Metric.rowGap
    stack.translatesAutoresizingMaskIntoConstraints = false
    for label in [name, preview, folders] {
      label.lineBreakMode = .byTruncatingTail
      label.maximumNumberOfLines = 1
      label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }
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
    folders.textColor = selected ? .alternateSelectedControlTextColor.withAlphaComponent(0.7) : .tertiaryLabelColor
  }

  func show(_ hit: NoteHit) {
    let title = hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title
    let place = NoteFolders(path: hit.meta.path)
    name.stringValue = title
    preview.stringValue = hit.preview.isEmpty ? "No additional text" : hit.preview
    folders.stringValue = place.line
    folders.isHidden = place.isEmpty
    setAccessibilityElement(true)
    setAccessibilityRole(.row)
    setAccessibilityLabel([title, preview.stringValue, place.isEmpty ? nil : "in " + place.line].compactMap { $0 }.joined(separator: ", "))
    setAccessibilityIdentifier("noteRow." + hit.meta.id)
  }
}

import AppKit

/// A task's check, title, date buttons and note, laid out as `TaskLineFit` says for the room there is.
final class TaskCell: NSTableCellView, NSTextFieldDelegate {
  static let reuse = NSUserInterfaceItemIdentifier("task")
  private static let titleHeight = NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: NSFont.systemFontSize))
  private static let padding = Metric.listRow.compactPadding - 1
  static var height: CGFloat { (padding * 2 + titleHeight + Metric.rowGap + Metric.taskLine).rounded(.up) }

  private let box = TaskChipButton()
  private let title = NSTextField(labelWithString: "")
  private let due = TaskChipButton(), reminder = TaskChipButton(), repeats = TaskChipButton(), more = TaskChipButton()
  private let note = TaskChipButton()

  private var line: TaskListLine.Row?
  private var actions: TaskTableActions?
  private var words: TaskChipWords?
  /// Raised when dates or times are to be written another way: the language, the clock, the time zone or the day.
  static var wording = 0
  private var shownWording = -1
  /// The rename the title is shown for, and so the one an open editor writes to.
  private(set) var rename: TaskRename?
  /// What the title held when Escape or Return ended it, so its end is not written twice.
  private var ended = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    title.delegate = self
    title.focusRingType = .none
    title.usesSingleLineMode = true
    title.cell?.isScrollable = true
    for view in [box, title, due, reminder, repeats, more, note] as [NSView] { addSubview(view) }
    box.run = { [weak self] in self?.send { actions, line in actions.check(line.item) } }
    note.run = { [weak self] in self?.send { actions, line in actions.open(line.item) } }
    note.font = .preferredFont(forTextStyle: .caption1)
    note.alignment = .right
    note.setAccessibilityRole(.link)
    for (button, field) in [(due, TaskChoiceField.due), (reminder, .reminder), (repeats, .repeats)] {
      button.opensMenu = true
      button.run = { [weak self, weak button] in
        guard let button else { return }
        self?.send { actions, line in
          let item = line.item
          let options = TaskOptions(schedule: item.task.schedule, set: { actions.set(item, $0) }, custom: { actions.schedule(item, $0) })
          TaskMenu.open(options.items(field), below: button)
        }
      }
    }
    more.run = { [weak self] in
      guard let self else { return }
      self.send { actions, line in TaskMenu.open(actions.menu(line), below: self.more) }
    }
    more.opensMenu = true
    more.symbol = TaskChipWords.moreSymbol
    more.toolTip = TaskChipWords.moreHelp
    more.setAccessibilityLabel(TaskChipWords.moreLabel)
    more.tint = Metric.taskChipColor
  }
  required init?(coder: NSCoder) { nil }

  override var isFlipped: Bool { true }

  private func send(_ run: (TaskTableActions, TaskListLine.Row) -> Void) {
    if let actions, let line { run(actions, line) }
  }

  /// Run from the row as it is now, since its note's other tasks may have changed without a redraw.
  private func perform(_ action: String, for id: String) {
    send { actions, line in
      guard line.item.id == id else { return }
      for case let .command(name, _, run) in actions.voiceOver(line) where name == action { return run() }
    }
  }

  private var editing: Bool { title.currentEditor() != nil }

  var rowID: String? { line?.item.id }

  func show(_ line: TaskListLine.Row, rename: TaskRename?, actions: TaskTableActions) {
    let same = self.line?.item.id == line.item.id
    // A cell taken for another rename writes the title typed in it first.
    if editing, rename?.key != self.rename?.key { window?.makeFirstResponder(enclosingTableView) }
    let changed = same && self.line?.item != line.item
    // What the row does is always the latest; what it shows is only redone when that differs.
    let unchanged = line.looks(like: self.line) && self.rename == rename && shownWording == Self.wording
    self.line = line
    self.actions = actions
    self.rename = rename
    if unchanged { return }
    shownWording = Self.wording
    let item = line.item, done = item.task.done, name = item.task.title
    let words = TaskChipWords(item.task.schedule)
    self.words = words

    box.isHidden = !item.canCheck() && !done
    box.symbol = item.canCheck() ? (done ? Metric.taskCheck.done : Metric.taskCheck.open) : "checkmark"
    box.symbolSize = NSFont.systemFontSize
    box.tint = item.canCheck() ? (done ? .controlAccentColor : .secondaryLabelColor) : .labelColor
    box.isEnabled = item.canCheck()
    box.dims = false
    // The open circle keeps the fainter look it has always been drawn with.
    box.faint = item.canCheck() && !done
    box.setAccessibilityLabel(!item.canCheck() ? "Completed" : done ? "Uncheck \(name)" : "Check \(name)")

    showTitle()

    let schedulable = !done && item.task.canSchedule
    for (button, symbol, set, help) in [
      (due, TaskChipWords.dueSymbol, words.due, words.dueHelp),
      (reminder, TaskChipWords.reminderSymbol, words.reminder, words.reminderHelp),
      (repeats, TaskChipWords.repeatSymbol, words.repetition, words.repeatHelp),
    ] {
      button.symbol = symbol
      button.tint = set != nil && button === due && line.overdue ? .systemRed : Metric.taskChipColor
      button.isEnabled = schedulable
      button.toolTip = help
      button.setAccessibilityLabel(help)
    }
    note.words = item.title
    note.tint = .secondaryLabelColor
    note.toolTip = "Open \(item.location)"
    note.setAccessibilityLabel(item.title)

    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel(line.overdue ? "Overdue, \(name)" : name)
    // Plain buttons only. With the date menus in here, VoiceOver's press ran "Date…" instead of choosing the row.
    setAccessibilityCustomActions(actions.voiceOver(line).compactMap { entry in
      guard case let .command(name, _, _) = entry else { return nil }
      return NSAccessibilityCustomAction(name: name) { [weak self] in
        self?.perform(name, for: item.id)
        return true
      }
    })
    needsLayout = true
    if changed, !Motion.still { for view in [box, due, reminder, repeats] { Motion.arrive(view) } }
  }

  override func accessibilityPerformPress() -> Bool {
    send { actions, line in actions.choose(line.item) }
    return true
  }

  private var enclosingTableView: NSTableView? {
    var view = superview
    while let each = view, !(each is NSTableView) { view = each.superview }
    return view as? NSTableView
  }

  // MARK: The title

  private func showTitle() {
    guard let item = line?.item else { return }
    let renaming = rename != nil
    title.isEditable = renaming
    title.isSelectable = renaming
    title.setAccessibilityLabel(renaming ? "Task title" : nil)
    if let typed = rename?.typed {
      title.toolTip = nil
      // Text being typed is left alone.
      if !editing {
        title.attributedStringValue = NSAttributedString(string: typed, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
      }
      return
    }
    if editing { window?.makeFirstResponder(enclosingTableView) }
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    var attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: item.task.done ? NSColor.secondaryLabelColor : .labelColor, .paragraphStyle: style,
    ]
    if item.task.done { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
    title.attributedStringValue = NSAttributedString(string: item.task.title, attributes: attributes)
    let canRename = actions?.canRename(item) == true
    title.toolTip = "\(item.task.title)\nDouble-click to \(canRename ? "rename" : "open in the note")"
  }

  private var font: NSFont { .systemFont(ofSize: NSFont.systemFontSize) }

  func titleContains(_ point: NSPoint) -> Bool { title.frame.contains(point) }

  func editTitle(selecting: NSRange? = nil) {
    guard title.isEditable else { return }
    ended = false
    window?.makeFirstResponder(title)
    if let selecting, let editor = title.currentEditor() {
      let length = (title.stringValue as NSString).length
      let start = min(selecting.location, length)
      editor.selectedRange = NSRange(location: start, length: min(selecting.length, length - start))
    }
  }

  /// Closes the editor without writing: the rename is going to another row.
  func releaseTitle() {
    ended = true
    window?.makeFirstResponder(enclosingTableView)
  }

  func controlTextDidChange(_ notification: Notification) {
    if let key = rename?.key { actions?.typed(key, title.stringValue) }
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    guard let key = rename?.key, let actions else { return false }
    switch selector {
    case #selector(NSResponder.cancelOperation(_:)):
      ended = true
      actions.cancelRename(key)
      window?.makeFirstResponder(enclosingTableView)
    case #selector(NSResponder.insertNewline(_:)):
      // Return writes the title. A refused one takes the keyboard back, to be put right.
      ended = true
      window?.makeFirstResponder(enclosingTableView)
      Task { @MainActor [weak self] in
        guard !(await actions.commit(key)), let self, self.rename?.key == key, self.window?.firstResponder === self.enclosingTableView
        else { return }
        self.editTitle()
      }
    default: return false
    }
    return true
  }

  /// Leaving the title any other way writes it.
  func controlTextDidEndEditing(_ notification: Notification) {
    defer { ended = false }
    guard !ended, let key = rename?.key, let actions else { return }
    Task { @MainActor in _ = await actions.commit(key) }
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    guard let line, let words else { return }
    let text = Self.padding + Self.titleHeight + Metric.rowGap
    let left = box.isHidden ? 0 : Metric.taskSymbol + Metric.gap
    let room = max(bounds.width - left, 0)
    box.place(NSRect(x: 0, y: Self.padding, width: Metric.taskSymbol, height: Self.titleHeight), atStart: true)
    title.frame = NSRect(x: left - 2, y: Self.padding, width: room + 2, height: Self.titleHeight)

    let widths = words.widths(noteName: line.item.title)
    let fit = TaskLineFit.fitting(room, widths)
    due.words = fit.short ? words.dueShort : words.due
    reminder.words = fit.words ? (fit.short ? words.reminderShort : words.reminder) : nil
    repeats.words = fit.words ? words.repetition : nil
    let parts = widths.parts(fit)
    var x = left
    for (part, button) in [(TaskLineFit.Part.due, due), (.reminder, reminder), (.repeats, repeats), (.more, more)] {
      let width = parts.first { $0.part == part }?.width
      button.isHidden = width == nil
      guard let width else { continue }
      button.place(NSRect(x: x, y: text, width: width, height: Metric.taskLine))
      x += width + widths.gap
    }
    // The note takes what is left, shortened before it is given up.
    note.isHidden = !fit.note
    let width = min(note.textWidth, max(bounds.width - x, 0))
    note.place(NSRect(x: bounds.width - width, y: text, width: width, height: Metric.taskLine), atEnd: true)
  }
}

/// A symbol, words or both, drawn in exactly the room `TaskLineFit` counted for them.
final class TaskChipButton: NSButton {
  var run: () -> Void = {}
  var symbol: String? { didSet { if symbol != oldValue { needsDisplay = true } } }
  var symbolSize = NSFont.smallSystemFontSize { didSet { if symbolSize != oldValue { needsDisplay = true } } }
  var words: String? { didSet { if words != oldValue { needsDisplay = true } } }
  var tint = NSColor.secondaryLabelColor { didSet { if tint != oldValue { needsDisplay = true } } }
  /// False where a button that cannot be pressed still reads at full strength.
  var dims = true
  var faint = false
  /// The date, reminder, repeat and "…" buttons: a click shows a menu.
  var opensMenu = false

  init() {
    super.init(frame: .zero)
    title = ""
    isBordered = false
    font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    target = self
    action = #selector(pressed)
  }
  required init?(coder: NSCoder) { nil }

  @objc private func pressed() { run() }

  /// How far the button's frame reaches past what it draws, so that it is `Metric.clickMin` square or more.
  private var reach = NSEdgeInsets() { didSet { needsDisplay = true } }
  /// Where it draws, in its own coordinates.
  var drawn: NSRect {
    NSRect(x: reach.left, y: reach.top, width: bounds.width - reach.left - reach.right, height: bounds.height - reach.top - reach.bottom)
  }

  /// Draws in `rect`. A button at the line's start or end grows only inward: the row takes no click outside itself.
  func place(_ rect: NSRect, atStart: Bool = false, atEnd: Bool = false) {
    let x = max(Metric.clickMin - rect.width, 0), y = max(Metric.clickMin - rect.height, 0) / 2
    let left = atStart ? 0 : atEnd ? x : x / 2
    reach = NSEdgeInsets(top: y, left: left, bottom: y, right: x - left)
    frame = NSRect(x: rect.minX - left, y: rect.minY - y, width: rect.width + x, height: rect.height + y * 2)
  }

  /// A held key presses once: a repeating task must not move on twice.
  override func keyDown(with event: NSEvent) {
    if !event.isARepeat { super.keyDown(with: event) }
  }

  private var attributes: [NSAttributedString.Key: Any] {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    style.alignment = alignment == .right ? .right : .left
    return [.font: font ?? .systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: color, .paragraphStyle: style]
  }

  private var color: NSColor { isEnabled || !dims ? tint : tint.withAlphaComponent(tint.alphaComponent * Metric.faded) }

  var textWidth: CGFloat { ((words ?? "") as NSString).size(withAttributes: attributes).width.rounded(.up) }

  override func draw(_ dirtyRect: NSRect) {
    let area = drawn
    var left = area.minX
    // A symbol colored with a see-through color comes out see-through twice over, much fainter than words in the same
    // color. So it is made solid and drawn at the color's strength.
    if let symbol, let image = SymbolImages.image(symbol, size: symbolSize, color: tint.withAlphaComponent(1), in: effectiveAppearance) {
      let size = image.size
      image.draw(
        in: NSRect(x: area.minX + (Metric.taskSymbol - size.width) / 2, y: area.midY - size.height / 2, width: size.width, height: size.height),
        from: .zero, operation: .sourceOver, fraction: tint.alphaComponent * (faint ? tint.alphaComponent : 1) * (isEnabled || !dims ? 1 : Metric.faded),
        respectFlipped: true, hints: nil)
      left += Metric.taskSymbol + Metric.taskSymbolGap
    }
    guard let words else { return }
    let height = (words as NSString).size(withAttributes: attributes).height
    (words as NSString).draw(
      with: NSRect(x: left, y: area.midY - height / 2, width: area.maxX - left, height: height),
      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes)
  }

  override var focusRingMaskBounds: NSRect { drawn }
  override func drawFocusRingMask() { drawn.fill() }
}

/// The rows' symbols, each built once: a new image looks its drawing up again every time it is drawn.
@MainActor private enum SymbolImages {
  private struct Key: Hashable {
    let name: String
    let size: CGFloat
    let color: NSColor
    let appearance: NSAppearance.Name
  }
  private static var made: [Key: NSImage] = [:]
  /// The accent or the system's colours changed: images hold what they drew.
  private static let watch: NSObjectProtocol = NotificationCenter.default.addObserver(
    forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main
  ) { _ in MainActor.assumeIsolated { made = [:] } }

  static func image(_ name: String, size: CGFloat, color: NSColor, in appearance: NSAppearance) -> NSImage? {
    _ = watch
    let key = Key(name: name, size: size, color: color, appearance: appearance.name)
    if let image = made[key] { return image }
    let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: size, weight: .regular).applying(.init(paletteColors: [color])))
    made[key] = image
    return image
  }
}

/// The line that starts a new task.
final class NewTaskCell: NSTableCellView {
  static let reuse = NSUserInterfaceItemIdentifier("newTask")
  var run: () -> Void = {}

  override init(frame: NSRect) {
    super.init(frame: frame)
    identifier = Self.reuse
    let button = NSButton(title: "New Task", target: self, action: #selector(pressed))
    button.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
    button.imagePosition = .imageLeading
    button.isBordered = false
    button.contentTintColor = .secondaryLabelColor
    button.translatesAutoresizingMaskIntoConstraints = false
    addSubview(button)
    NSLayoutConstraint.activate([
      button.leadingAnchor.constraint(equalTo: leadingAnchor),
      button.centerYAnchor.constraint(equalTo: centerYAnchor),
      button.heightAnchor.constraint(greaterThanOrEqualToConstant: Metric.clickMin),
    ])
  }
  required init?(coder: NSCoder) { nil }

  @objc private func pressed() { run() }
}
